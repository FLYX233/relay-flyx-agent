package connectionaudit

import (
	"bytes"
	"context"
	"encoding/binary"
	"encoding/json"
	"io"
	"net"
	"net/netip"
	"strconv"
	"time"

	"github.com/go-gost/relay"
)

const (
	tunnelAuditMarker = "flyx.audit.origin.v1"
	maxTunnelTag      = 512
)

type originTagKey struct{}

func WithOrigin(ctx context.Context, nodeID, tunnelID int64, service, protocol, target string, listener net.Addr) context.Context {
	r := active.Load()
	if r == nil || r.tunnelCrypto == nil || (protocol != "tcp" && protocol != "udp") {
		return ctx
	}
	ingress, ok := address(listener)
	if !ok || len(service) > 80 || len(target) > 260 {
		return ctx
	}
	host, portText, err := net.SplitHostPort(target)
	port, portErr := strconv.ParseUint(portText, 10, 16)
	if err != nil || portErr != nil || port == 0 {
		return ctx
	}
	var targetIP string
	if ip, err := netip.ParseAddr(host); err == nil {
		targetIP = ip.WithZone("").Unmap().String()
	}
	payload, err := json.Marshal(struct {
		NodeID      int64  `json:"n"`
		TunnelID    int64  `json:"t"`
		Service     string `json:"s"`
		Protocol    string `json:"p"`
		IngressPort uint16 `json:"i"`
		TargetPort  uint16 `json:"d"`
		TargetIP    string `json:"a,omitempty"`
		At          int64  `json:"m"`
	}{nodeID, tunnelID, service, protocol, ingress.Port(), uint16(port), targetIP, time.Now().UnixMilli()})
	if err != nil {
		return ctx
	}
	sealed, err := r.tunnelCrypto.Encrypt(payload)
	if err != nil {
		return ctx
	}
	return WithTunnelTag(ctx, strconv.FormatInt(nodeID, 10)+":"+sealed)
}

func WithTunnelTag(ctx context.Context, tag string) context.Context {
	return context.WithValue(ctx, originTagKey{}, tag)
}

func OriginFeature(ctx context.Context) relay.Feature {
	tag, _ := ctx.Value(originTagKey{}).(string)
	if tag == "" || len(tag) > maxTunnelTag {
		return nil
	}
	return &originFeature{tag: tag}
}

// A Relay v1 Tunnel feature has a 20-byte ID. Legacy Relay decoders ignore
// bytes after the ID, and the native relay handler ignores the feature.
type originFeature struct {
	relay.TunnelFeature
	tag string
}

func (f *originFeature) Encode() ([]byte, error) {
	return []byte(tunnelAuditMarker + f.tag), nil
}

// ReadOrigin validates the complete Relay request using the standard decoder
// and recovers the optional extension from the same, length-limited header.
func ReadOrigin(request *relay.Request, reader io.Reader) (string, error) {
	var wire bytes.Buffer
	if _, err := request.ReadFrom(io.TeeReader(reader, &wire)); err != nil {
		return "", err
	}
	features := wire.Bytes()[4:]
	var tag string
	for len(features) >= 3 {
		length := int(binary.BigEndian.Uint16(features[1:3]))
		field := features[3 : 3+length]
		if relay.FeatureType(features[0]) == relay.FeatureTunnel && bytes.HasPrefix(field, []byte(tunnelAuditMarker)) {
			if tag != "" || len(field) > len(tunnelAuditMarker)+maxTunnelTag || len(field) == len(tunnelAuditMarker) {
				return "", nil
			}
			tag = string(field[len(tunnelAuditMarker):])
		}
		features = features[3+length:]
	}
	return tag, nil
}

func ObserveTunnel(ctx context.Context, tunnelID int64, protocol string, conn net.Conn) net.Conn {
	r := active.Load()
	tag, _ := ctx.Value(originTagKey{}).(string)
	if r == nil || conn == nil || tag == "" || (protocol != "tcp" && protocol != "udp") {
		return conn
	}
	return r.observe(event{Protocol: protocol, TunnelID: tunnelID, Origin: tag}, conn)
}
