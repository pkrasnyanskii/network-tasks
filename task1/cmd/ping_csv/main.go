package main

import (
	"encoding/csv"
	"fmt"
	"os"
	"os/exec"
	"regexp"
	"runtime"
	"strconv"
	"time"
)

var domains = []string{
	"google.com",
	"github.com",
	"youtube.com",
	"stackoverflow.com",
	"reddit.com",
	"wikipedia.org",
	"amazon.com",
	"cloudflare.com",
	"twitter.com",
	"linkedin.com",
}

type PingResult struct {
	Domain      string
	AvgRTT      float64
	MinRTT      float64
	MaxRTT      float64
	PacketLoss  float64
	Reachable   bool
	Timestamp   string
}

func ping(domain string) PingResult {
	r := PingResult{
		Domain:    domain,
		Timestamp: time.Now().Format("2006-01-02 15:04:05"),
	}

	var cmd *exec.Cmd
	if runtime.GOOS == "windows" {
		cmd = exec.Command("ping", "-n", "4", domain)
	} else {
		cmd = exec.Command("ping", "-c", "4", domain)
	}

	out, err := cmd.Output()
	if err != nil {
		r.PacketLoss = 100
		return r
	}

	output := string(out)
	r.Reachable = true

	if runtime.GOOS == "windows" {
		avgRe := regexp.MustCompile(`Average = (\d+)ms`)
		minRe := regexp.MustCompile(`Minimum = (\d+)ms`)
		maxRe := regexp.MustCompile(`Maximum = (\d+)ms`)
		lossRe := regexp.MustCompile(`\((\d+)% loss\)`)

		if m := avgRe.FindStringSubmatch(output); len(m) > 1 {
			r.AvgRTT, _ = strconv.ParseFloat(m[1], 64)
		}
		if m := minRe.FindStringSubmatch(output); len(m) > 1 {
			r.MinRTT, _ = strconv.ParseFloat(m[1], 64)
		}
		if m := maxRe.FindStringSubmatch(output); len(m) > 1 {
			r.MaxRTT, _ = strconv.ParseFloat(m[1], 64)
		}
		if m := lossRe.FindStringSubmatch(output); len(m) > 1 {
			r.PacketLoss, _ = strconv.ParseFloat(m[1], 64)
		}
	} else {
		rttRe := regexp.MustCompile(`rtt min/avg/max/mdev = ([\d.]+)/([\d.]+)/([\d.]+)`)
		lossRe := regexp.MustCompile(`(\d+)% packet loss`)

		if m := rttRe.FindStringSubmatch(output); len(m) > 3 {
			r.MinRTT, _ = strconv.ParseFloat(m[1], 64)
			r.AvgRTT, _ = strconv.ParseFloat(m[2], 64)
			r.MaxRTT, _ = strconv.ParseFloat(m[3], 64)
		}
		if m := lossRe.FindStringSubmatch(output); len(m) > 1 {
			r.PacketLoss, _ = strconv.ParseFloat(m[1], 64)
		}
	}

	return r
}

func main() {
	fmt.Println("Pinging 10 domains...\n")

	results := make([]PingResult, 0, len(domains))
	for _, d := range domains {
		fmt.Printf("  %-25s ", d)
		r := ping(d)
		results = append(results, r)
		if r.Reachable {
			fmt.Printf("avg=%.1fms  min=%.1fms  max=%.1fms  loss=%.0f%%\n",
				r.AvgRTT, r.MinRTT, r.MaxRTT, r.PacketLoss)
		} else {
			fmt.Println("UNREACHABLE")
		}
	}

	file, err := os.Create("ping_results.csv")
	if err != nil {
		fmt.Fprintln(os.Stderr, "Error creating file:", err)
		os.Exit(1)
	}
	defer file.Close()

	w := csv.NewWriter(file)
	defer w.Flush()

	w.Write([]string{"domain", "avg_rtt_ms", "min_rtt_ms", "max_rtt_ms", "packet_loss_pct", "reachable", "timestamp"})
	for _, r := range results {
		reachable := "yes"
		if !r.Reachable {
			reachable = "no"
		}
		w.Write([]string{
			r.Domain,
			strconv.FormatFloat(r.AvgRTT, 'f', 2, 64),
			strconv.FormatFloat(r.MinRTT, 'f', 2, 64),
			strconv.FormatFloat(r.MaxRTT, 'f', 2, 64),
			strconv.FormatFloat(r.PacketLoss, 'f', 1, 64),
			reachable,
			r.Timestamp,
		})
	}

	fmt.Printf("\nSaved to ping_results.csv (%d rows)\n", len(results))
}
