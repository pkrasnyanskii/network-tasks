// Traceroute utility in Go using raw ICMP sockets.
// Requires administrator (Windows) or root (Linux) privileges.
//
// Build:  go build -o traceroute.exe ./cmd/traceroute
// Run:    traceroute.exe google.com
package main

import (
	"fmt"
	"net"
	"os"
	"strings"
	"time"

	"golang.org/x/net/icmp"
	"golang.org/x/net/ipv4"
)

const (
	maxHops      = 30
	probeTimeout = 3 * time.Second
	icmpProto    = 1 // IANA protocol number for ICMP
)

func main() {
	if len(os.Args) < 2 {
		fmt.Fprintln(os.Stderr, "Usage: traceroute <host>")
		fmt.Fprintln(os.Stderr, "Note: requires administrator/root privileges")
		os.Exit(1)
	}

	host := os.Args[1]
	addrs, err := net.LookupHost(host)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Cannot resolve %q: %v\n", host, err)
		os.Exit(1)
	}
	destStr := addrs[0]
	dest := net.ParseIP(destStr)

	fmt.Printf("traceroute to %s (%s), max %d hops\n\n", host, destStr, maxHops)

	conn, err := icmp.ListenPacket("ip4:icmp", "0.0.0.0")
	if err != nil {
		fmt.Fprintf(os.Stderr, "Cannot open raw socket: %v\n", err)
		fmt.Fprintln(os.Stderr, "Run as administrator/root and try again.")
		os.Exit(1)
	}
	defer conn.Close()

	id := os.Getpid() & 0xffff

	for ttl := 1; ttl <= maxHops; ttl++ {
		hopIP, rtt, reached, probeErr := probe(conn, dest, ttl, id)
		if probeErr != nil {
			fmt.Printf("%2d  * * *  (%v)\n", ttl, probeErr)
			continue
		}

		label := hopIP
		if names, e := net.LookupAddr(hopIP); e == nil && len(names) > 0 {
			label = fmt.Sprintf("%s (%s)", strings.TrimSuffix(names[0], "."), hopIP)
		}

		fmt.Printf("%2d  %-52s  %.3f ms\n", ttl, label, ms(rtt))

		if reached {
			fmt.Println("\nDestination reached.")
			break
		}
	}
}

func probe(conn *icmp.PacketConn, dest net.IP, ttl, id int) (hopIP string, rtt time.Duration, reached bool, err error) {
	if err = conn.IPv4PacketConn().SetTTL(ttl); err != nil {
		return
	}
	if err = conn.SetDeadline(time.Now().Add(probeTimeout)); err != nil {
		return
	}

	msg := icmp.Message{
		Type: ipv4.ICMPTypeEcho,
		Code: 0,
		Body: &icmp.Echo{
			ID:   id,
			Seq:  ttl,
			Data: []byte("TRACEROUTE-GO"),
		},
	}
	wb, err := msg.Marshal(nil)
	if err != nil {
		return
	}

	start := time.Now()
	if _, err = conn.WriteTo(wb, &net.IPAddr{IP: dest}); err != nil {
		return
	}

	buf := make([]byte, 1500)
	for {
		var n int
		var peer net.Addr
		n, peer, err = conn.ReadFrom(buf)
		if err != nil {
			err = fmt.Errorf("timeout")
			return
		}
		rtt = time.Since(start)

		rm, parseErr := icmp.ParseMessage(icmpProto, buf[:n])
		if parseErr != nil {
			continue
		}

		hopIP = peer.String()
		switch rm.Type {
		case ipv4.ICMPTypeTimeExceeded:
			err = nil
			return
		case ipv4.ICMPTypeEchoReply:
			if echo, ok := rm.Body.(*icmp.Echo); ok && echo.ID == id {
				reached = true
				err = nil
				return
			}
		}
	}
}

func ms(d time.Duration) float64 {
	return float64(d.Microseconds()) / 1000.0
}
