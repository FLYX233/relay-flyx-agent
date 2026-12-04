package connectionaudit

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
	"sync/atomic"
	"time"

	"github.com/go-gost/core/logger"
	"github.com/go-gost/x/internal/util/crypto"
)

const batchSize = 128

type reporter struct {
	endpoint     string
	secret       string
	crypto       *crypto.AESCrypto
	tunnelCrypto *crypto.AESCrypto
	client       *http.Client
	queue        chan event
	dropped      atomic.Uint64
}

func Start(ctx context.Context, endpoint, secret string) error {
	target, err := url.Parse(endpoint)
	if err != nil || target.Scheme != "https" || target.Hostname() == "" || target.User != nil {
		return errors.New("connection audit requires a valid HTTPS endpoint")
	}
	cipher, err := crypto.NewAESCrypto(secret)
	if err != nil {
		return err
	}
	tunnelCipher, err := crypto.NewAESCrypto("flyx-tunnel-audit-v1\x00" + secret)
	if err != nil {
		return err
	}
	r := &reporter{
		endpoint: endpoint, secret: secret, crypto: cipher, tunnelCrypto: tunnelCipher, queue: make(chan event, 2048),
		client: &http.Client{
			Timeout:       5 * time.Second,
			CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse },
		},
	}
	if active.CompareAndSwap(nil, r) {
		go r.run(ctx)
	}
	return nil
}

func (r *reporter) run(ctx context.Context) {
	defer active.CompareAndSwap(r, nil)
	ticker := time.NewTicker(time.Second)
	defer ticker.Stop()
	warnings := time.NewTicker(time.Minute)
	defer warnings.Stop()
	batch := make([]event, 0, batchSize)
	flush := func() {
		if len(batch) == 0 {
			return
		}
		if err := r.send(ctx, batch); err != nil && ctx.Err() == nil {
			r.dropped.Add(uint64(len(batch)))
		}
		batch = batch[:0]
	}
	for {
		select {
		case <-ctx.Done():
			return
		case item := <-r.queue:
			batch = append(batch, item)
			if len(batch) == batchSize {
				flush()
			}
		case <-ticker.C:
			flush()
		case <-warnings.C:
			if count := r.dropped.Swap(0); count > 0 {
				logger.Default().Warnf("connection audit: %d events dropped or rejected in the last minute", count)
			}
		}
	}
}

func (r *reporter) send(ctx context.Context, batch []event) error {
	raw, err := json.Marshal(batch)
	if err != nil {
		return err
	}
	payload, err := r.crypto.Encrypt(raw)
	if err != nil {
		return err
	}
	if retry, err := r.post(ctx, payload); !retry || err == nil {
		return err
	}
	timer := time.NewTimer(time.Second)
	defer timer.Stop()
	select {
	case <-ctx.Done():
		return ctx.Err()
	case <-timer.C:
	}
	_, err = r.post(ctx, payload)
	return err
}

func (r *reporter) post(ctx context.Context, payload string) (bool, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, r.endpoint, strings.NewReader(payload))
	if err != nil {
		return false, err
	}
	req.Header.Set("Authorization", r.secret)
	req.Header.Set("Content-Type", "text/plain")
	resp, err := r.client.Do(req)
	if err != nil {
		return true, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return resp.StatusCode >= 500 || resp.StatusCode == http.StatusTooManyRequests,
			fmt.Errorf("connection audit upload HTTP %d", resp.StatusCode)
	}
	var ack struct {
		Unmatched *uint64 `json:"unmatched"`
	}
	if err := json.NewDecoder(io.LimitReader(resp.Body, 1024)).Decode(&ack); err != nil || ack.Unmatched == nil {
		return true, errors.New("connection audit upload not acknowledged")
	}
	r.dropped.Add(*ack.Unmatched)
	return false, nil
}
