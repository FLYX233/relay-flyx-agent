package connectionaudit

import (
	"bytes"
	"context"
	"io"
	"net"
	"testing"

	"github.com/go-gost/relay"
	"github.com/go-gost/x/internal/util/crypto"
)

func TestTunnelOriginSurvivesRelayAndPreservesLegacyRequests(t *testing.T) {
	cipher, err := crypto.NewAESCrypto("flyx-tunnel-audit-v1\x00entry-key")
	if err != nil {
		t.Fatal(err)
	}
	r := &reporter{tunnelCrypto: cipher}
	active.Store(r)
	t.Cleanup(func() { active.CompareAndSwap(r, nil) })

	ctx := WithOrigin(context.Background(), 17, 23, "41_12_0_tcp", "tcp",
		"198.51.100.2:443", &net.TCPAddr{IP: net.IPv4zero, Port: 31001})
	origin := OriginFeature(ctx)
	if origin == nil {
		t.Fatal("missing origin feature")
	}
	tag, _ := ctx.Value(originTagKey{}).(string)
	destination := &relay.AddrFeature{}
	if err := destination.ParseFrom("198.51.100.2:443"); err != nil {
		t.Fatal(err)
	}
	const payload = "client payload"
	wire := func(origin relay.Feature) *bytes.Buffer {
		t.Helper()
		request := relay.Request{Version: relay.Version1, Cmd: relay.CmdConnect,
			Features: []relay.Feature{destination, origin}}
		var buffer bytes.Buffer
		if _, err := request.WriteTo(&buffer); err != nil {
			t.Fatal(err)
		}
		buffer.WriteString(payload)
		return &buffer
	}
	legacy := wire(origin)
	var legacyRequest relay.Request
	if _, err := legacyRequest.ReadFrom(legacy); err != nil || len(legacyRequest.Features) != 2 || legacy.String() != payload {
		t.Fatalf("legacy relay lost address or payload: %+v, %q, %v", legacyRequest, legacy, err)
	}
	for range 2 {
		requestWire := wire(origin)
		var request relay.Request
		nextTag, err := ReadOrigin(&request, requestWire)
		remaining, payloadErr := io.ReadAll(requestWire)
		if err != nil || nextTag != tag || request.Cmd != relay.CmdConnect || payloadErr != nil || string(remaining) != payload {
			t.Fatalf("tunnel Relay lost origin or payload: cmd=%v payload=%q, errors=%v/%v", request.Cmd, remaining, err, payloadErr)
		}
		origin = OriginFeature(WithTunnelTag(context.Background(), nextTag))
	}
}
