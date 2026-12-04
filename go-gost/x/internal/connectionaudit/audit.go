package connectionaudit

import (
	"crypto/rand"
	"encoding/hex"
	"net"
	"net/netip"
	"sync"
	"sync/atomic"
	"time"
)

var active atomic.Pointer[reporter]

type event struct {
	ID          string `json:"id"`
	Service     string `json:"service"`
	Protocol    string `json:"protocol"`
	IngressPort uint16 `json:"ingressPort"`
	Source      string `json:"source"`
	Destination string `json:"destination"`
	At          int64  `json:"at"`
	TunnelID    int64  `json:"tunnelId,omitempty"`
	Origin      string `json:"origin,omitempty"`
}

// Observe records a successful TCP dial or the first successful UDP write.
// It uses the endpoints of the actual outbound socket.
func Observe(service, protocol string, listener net.Addr, conn net.Conn) net.Conn {
	r := active.Load()
	if r == nil || conn == nil || listener == nil || (protocol != "tcp" && protocol != "udp") {
		return conn
	}
	ingress, ingressOK := address(listener)
	if !ingressOK {
		return conn
	}
	return r.observe(event{Service: service, Protocol: protocol, IngressPort: ingress.Port()}, conn)
}

func (r *reporter) observe(entry event, conn net.Conn) net.Conn {
	src, srcOK := address(conn.LocalAddr())
	dst, dstOK := address(conn.RemoteAddr())
	if !srcOK || !dstOK || src.Addr().IsUnspecified() || dst.Addr().IsUnspecified() {
		return conn
	}
	entry.Source, entry.Destination = src.String(), dst.String()
	if entry.Protocol == "udp" {
		return &observedUDPConn{Conn: conn, reporter: r, entry: entry}
	}
	r.enqueue(entry)
	return conn
}

func address(addr net.Addr) (netip.AddrPort, bool) {
	if addr == nil {
		return netip.AddrPort{}, false
	}
	ap, err := netip.ParseAddrPort(addr.String())
	if err != nil || ap.Port() == 0 {
		return netip.AddrPort{}, false
	}
	return netip.AddrPortFrom(ap.Addr().WithZone("").Unmap(), ap.Port()), true
}

type observedUDPConn struct {
	net.Conn
	reporter *reporter
	entry    event
	once     sync.Once
}

func (c *observedUDPConn) Write(p []byte) (int, error) {
	n, err := c.Conn.Write(p)
	if n > 0 && err == nil {
		c.once.Do(func() { c.reporter.enqueue(c.entry) })
	}
	return n, err
}

func (r *reporter) enqueue(entry event) {
	var id [16]byte
	if _, err := rand.Read(id[:]); err != nil {
		r.dropped.Add(1)
		return
	}
	entry.ID = hex.EncodeToString(id[:])
	entry.At = time.Now().UnixMilli()
	select {
	case r.queue <- entry:
	default:
		r.dropped.Add(1)
	}
}
