package resource

import (
	"context"
	"errors"
	"io"
	"net"
	"net/url"
	"os"
	"path/filepath"
	"time"

	"github.com/metacubex/http"
	"github.com/metacubex/mihomo/common/utils"
	"github.com/metacubex/mihomo/component/ca"
	"github.com/metacubex/mihomo/component/dialer"
)

type MirrorHTTPVehicle struct {
	*HTTPVehicle
	urls     []string
	validate func([]byte) error
	client   *http.Client
}

func NewMirrorHTTPVehicle(primary, path string, fallbacks []string, header http.Header, sizeLimit int64, validate func([]byte) error) (*MirrorHTTPVehicle, error) {
	if len(fallbacks) > 4 {
		return nil, errors.New("too many provider mirrors")
	}
	urls := append([]string{primary}, fallbacks...)
	for _, value := range urls {
		u, err := url.Parse(value)
		if err != nil || u.Scheme != "https" || u.Hostname() == "" || u.User != nil || u.Fragment != "" {
			return nil, errors.New("provider mirrors require HTTPS without userinfo or fragment")
		}
	}
	if sizeLimit <= 0 || sizeLimit > 8<<20 {
		sizeLimit = 8 << 20
	}
	tlsConfig, err := ca.GetTLSConfig(ca.Option{})
	if err != nil {
		return nil, err
	}
	return &MirrorHTTPVehicle{
		HTTPVehicle: NewHTTPVehicle(primary, path, "", header, 4*time.Second, sizeLimit),
		urls:        urls, validate: validate,
		client: &http.Client{
			Transport: &http.Transport{DialContext: func(ctx context.Context, network, address string) (net.Conn, error) {
				return dialer.DialContext(ctx, network, address)
			}, TLSClientConfig: tlsConfig, DisableKeepAlives: true},
			CheckRedirect: func(_ *http.Request, _ []*http.Request) error { return http.ErrUseLastResponse },
		},
	}, nil
}

func (m *MirrorHTTPVehicle) Read(ctx context.Context, _ utils.HashType) ([]byte, utils.HashType, error) {
	for i, source := range m.urls {
		if ctx.Err() != nil {
			return nil, utils.HashType{}, ctx.Err()
		}
		buf, err := m.readSource(ctx, source, i == 0)
		if err == nil {
			return buf, utils.MakeHash(buf), nil
		}
	}
	return nil, utils.HashType{}, errors.New("all provider sources unavailable or invalid; keeping cached list")
}

func (m *MirrorHTTPVehicle) readSource(ctx context.Context, source string, primary bool) ([]byte, error) {
	ctx, cancel := context.WithTimeout(ctx, m.timeout)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, source, nil)
	if err != nil {
		return nil, err
	}
	if primary {
		req.Header = m.header.Clone()
	}
	resp, err := m.client.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return nil, errors.New("provider response rejected")
	}
	buf, err := io.ReadAll(io.LimitReader(resp.Body, m.sizeLimit+1))
	if err != nil {
		return nil, err
	}
	if len(buf) == 0 || int64(len(buf)) > m.sizeLimit {
		return nil, errors.New("invalid provider size")
	}
	if err := m.validate(buf); err != nil {
		return nil, err
	}
	return buf, nil
}

func (m *MirrorHTTPVehicle) Write(buf []byte) error {
	if err := os.MkdirAll(filepath.Dir(m.path), 0o700); err != nil {
		return err
	}
	f, err := os.CreateTemp(filepath.Dir(m.path), ".provider-*")
	if err != nil {
		return err
	}
	defer os.Remove(f.Name())
	if _, err = f.Write(buf); err == nil {
		err = f.Sync()
	}
	closeErr := f.Close()
	if err != nil {
		return err
	}
	if closeErr != nil {
		return closeErr
	}
	return os.Rename(f.Name(), m.path)
}

func (m *MirrorHTTPVehicle) Seed(buf []byte) error {
	if _, err := os.Stat(m.path); err == nil {
		return nil
	} else if !os.IsNotExist(err) {
		return err
	}
	if err := m.validate(buf); err != nil {
		return err
	}
	if err := m.Write(buf); err != nil {
		return err
	}
	return os.Chtimes(m.path, time.Unix(0, 0), time.Unix(0, 0))
}
