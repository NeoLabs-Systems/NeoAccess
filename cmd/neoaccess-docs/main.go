// Command neoaccess-docs generates the static HTML and Markdown API reference
// from internal/oauth so GitHub Pages publishes the exact same documentation
// that a running NeoAccess server serves at GET /api/docs and GET /llms.txt.
package main

import (
	"flag"
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"github.com/NeoLabs-Systems/neoaccess/internal/oauth"
)

const defaultOrigin = "https://neoaccess.example.com"

func main() {
	originFlag := flag.String("origin", "", "Origin URL shown in examples (defaults to NEOACCESS_DOCS_ORIGIN or https://neoaccess.example.com)")
	outFlag := flag.String("out", "build/api-docs", "Output directory for index.html and index.md")
	flag.Parse()

	origin := strings.TrimSpace(*originFlag)
	if origin == "" {
		origin = strings.TrimSpace(os.Getenv("NEOACCESS_DOCS_ORIGIN"))
	}
	if origin == "" {
		origin = defaultOrigin
	}
	origin = strings.TrimRight(origin, "/")
	if !strings.Contains(origin, "://") {
		fmt.Fprintf(os.Stderr, "error: --origin %q must include a scheme (e.g. https://access.example.com)\n", origin)
		os.Exit(1)
	}

	out := strings.TrimSpace(*outFlag)
	if out == "" {
		out = "build/api-docs"
	}

	md := oauth.Reference(origin, true)
	html, err := oauth.RenderDocsPage(md, false)
	if err != nil {
		fmt.Fprintf(os.Stderr, "error: %v\n", err)
		os.Exit(1)
	}

	if err := os.RemoveAll(out); err != nil {
		fmt.Fprintf(os.Stderr, "error: clear %s: %v\n", out, err)
		os.Exit(1)
	}
	if err := os.MkdirAll(out, 0o755); err != nil {
		fmt.Fprintf(os.Stderr, "error: create %s: %v\n", out, err)
		os.Exit(1)
	}

	mdPath := filepath.Join(out, "index.md")
	htmlPath := filepath.Join(out, "index.html")
	if err := os.WriteFile(mdPath, []byte(md), 0o644); err != nil {
		fmt.Fprintf(os.Stderr, "error: write %s: %v\n", mdPath, err)
		os.Exit(1)
	}
	if err := os.WriteFile(htmlPath, []byte(html), 0o644); err != nil {
		fmt.Fprintf(os.Stderr, "error: write %s: %v\n", htmlPath, err)
		os.Exit(1)
	}
	fmt.Printf("API docs written to %s\n  %s\n  %s\n", out, mdPath, htmlPath)
}
