package connectionaudit

import (
	"io"
	"net"
	"testing"
)

func TestObserveTCPAndUDPUsesActualSocketEndpoints(t *testing.T) {
	r := &reporter{queue: make(chan event, 4)}
	active.Store(r)
	t.Cleanup(func() { active.CompareAndSwap(r, nil) })
	tcp, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer tcp.Close()
	tc, err := net.Dial("tcp4", tcp.Addr().String())
	if err != nil {
		t.Fatal(err)
	}
	defer tc.Close()
	ingress := &net.TCPAddr{IP: net.IPv4zero, Port: 31001}
	Observe("1_2_0_tcp", "tcp", ingress, tc)
	select {
	case data := <-r.queue:
		if data.Protocol != "tcp" || data.Service != "1_2_0_tcp" || data.IngressPort != 31001 ||
			data.Source != tc.LocalAddr().String() || data.Destination != tcp.Addr().String() ||
			len(data.ID) != 32 || data.At <= 0 {
			t.Fatalf("unexpected TCP event: %+v", data)
		}
	default:
		t.Fatal("TCP connect did not generate an audit event")
	}

	udp, err := net.ListenUDP("udp4", &net.UDPAddr{IP: net.IPv4(127, 0, 0, 1)})
	if err != nil {
		t.Fatal(err)
	}
	defer udp.Close()
	uc, err := net.Dial("udp4", udp.LocalAddr().String())
	if err != nil {
		t.Fatal(err)
	}
	defer uc.Close()
	wrapped := Observe("2_3_0_udp", "udp", ingress, uc)
	if len(r.queue) != 0 {
		t.Fatal("opening a UDP socket must not record a sent datagram")
	}
	for range 2 {
		if _, err := io.WriteString(wrapped, "test payload"); err != nil {
			t.Fatal(err)
		}
	}
	if len(r.queue) != 1 {
		t.Fatalf("expected one UDP event, got %d", len(r.queue))
	}
	data := <-r.queue
	if data.Protocol != "udp" || data.Service != "2_3_0_udp" ||
		data.Source != uc.LocalAddr().String() || data.Destination != udp.LocalAddr().String() {
		t.Fatalf("unexpected UDP event: %+v", data)
	}
}
