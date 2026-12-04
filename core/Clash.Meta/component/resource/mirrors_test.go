package resource

import (
	"context"
	"crypto/x509"
	"errors"
	"io"
	stdhttp "net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/metacubex/http"
	"github.com/metacubex/mihomo/common/utils"
)

func TestMirrorRecoveryAndAtomicCache(t *testing.T) {
	primary := httptest.NewTLSServer(stdhttp.HandlerFunc(func(w stdhttp.ResponseWriter, r *stdhttp.Request) {
		if r.Header.Get("Authorization") != "Bearer primary-only" {
			t.Error("primary header missing")
		}
		io.WriteString(w, "<html>blocked</html>")
	}))
	defer primary.Close()
	broken := false
	mirror := httptest.NewTLSServer(stdhttp.HandlerFunc(func(w stdhttp.ResponseWriter, r *stdhttp.Request) {
		if r.Header.Get("Authorization") != "" || r.Header.Get("X-Subscription") != "" {
			t.Error("credential leaked to mirror")
		}
		if r.URL.RawQuery != "" {
			t.Error("primary query leaked to mirror")
		}
		if broken {
			io.WriteString(w, "invalid")
			return
		}
		io.WriteString(w, "valid-list")
	}))
	defer mirror.Close()
	path := filepath.Join(t.TempDir(), "cache")
	validate := func(b []byte) error {
		if string(b) != "valid-list" {
			return errors.New("invalid")
		}
		return nil
	}
	v, err := NewMirrorHTTPVehicle(primary.URL+"?token=private", path, []string{mirror.URL}, http.Header{
		"Authorization": {"Bearer primary-only"}, "X-Subscription": {"private"},
	}, 1024, validate)
	if err != nil {
		t.Fatal(err)
	}
	roots := x509.NewCertPool()
	roots.AddCert(primary.Certificate())
	roots.AddCert(mirror.Certificate())
	v.client.Transport.(*http.Transport).TLSClientConfig.RootCAs = roots
	buf, _, err := v.Read(context.Background(), utils.HashType{})
	if err != nil {
		t.Fatal(err)
	}
	if err := v.Write(buf); err != nil {
		t.Fatal(err)
	}
	if err := v.Write(buf); err != nil {
		t.Fatal("atomic replacement failed", err)
	}
	broken = true
	if _, _, err := v.Read(context.Background(), utils.HashType{}); err == nil {
		t.Fatal("invalid list accepted")
	}
	if saved, _ := os.ReadFile(path); string(saved) != "valid-list" {
		t.Fatal("cache was damaged")
	}
	if err := v.Seed([]byte("not-used")); err != nil {
		t.Fatal("existing cache replaced", err)
	}
	files, _ := os.ReadDir(filepath.Dir(path))
	if len(files) != 1 {
		t.Fatal("staging files leaked")
	}
}

func TestMirrorsRejectInsecureURLsAndCertificates(t *testing.T) {
	for _, source := range []string{"http://example.test/feed", "https://user:secret@example.test/feed", "https://example.test/feed#token"} {
		if _, err := NewMirrorHTTPVehicle("https://example.test", "unused", []string{source}, nil, 100, func([]byte) error { return nil }); err == nil {
			t.Fatal("unsafe source accepted")
		}
	}
	srv := httptest.NewTLSServer(stdhttp.HandlerFunc(func(w stdhttp.ResponseWriter, r *stdhttp.Request) { io.WriteString(w, "valid") }))
	defer srv.Close()
	v, _ := NewMirrorHTTPVehicle(srv.URL, filepath.Join(t.TempDir(), "cache"), nil, nil, 100, func([]byte) error { return nil })
	if _, _, err := v.Read(context.Background(), utils.HashType{}); err == nil {
		t.Fatal("untrusted TLS certificate accepted")
	}
}

func TestMirrorsRejectRedirectsOversizeAndCancellation(t *testing.T) {
	for _, mode := range []string{"redirect", "oversize", "cancel"} {
		t.Run(mode, func(t *testing.T) {
			srv := httptest.NewTLSServer(stdhttp.HandlerFunc(func(w stdhttp.ResponseWriter, r *stdhttp.Request) {
				if mode == "redirect" {
					stdhttp.Redirect(w, r, "http://insecure.invalid", 302)
					return
				}
				io.WriteString(w, strings.Repeat("x", 101))
			}))
			defer srv.Close()
			v, _ := NewMirrorHTTPVehicle(srv.URL, filepath.Join(t.TempDir(), "cache"), nil, nil, 100, func([]byte) error { return nil })
			roots := x509.NewCertPool()
			roots.AddCert(srv.Certificate())
			v.client.Transport.(*http.Transport).TLSClientConfig.RootCAs = roots
			ctx, cancel := context.WithCancel(context.Background())
			defer cancel()
			if mode == "cancel" {
				cancel()
			}
			if _, _, err := v.Read(ctx, utils.HashType{}); err == nil {
				t.Fatal("invalid response accepted")
			}
		})
	}
}
