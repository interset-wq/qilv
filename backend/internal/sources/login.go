package sources

import (
	"context"
	"errors"
	"strings"

	"github.com/guohuiyuan/music-lib/bilibili"
	"github.com/guohuiyuan/music-lib/kugou"
	"github.com/guohuiyuan/music-lib/model"
	"github.com/guohuiyuan/music-lib/netease"
	"github.com/guohuiyuan/music-lib/qq"
)

var ErrLoginUnsupported = errors.New("qr login is not supported for this source")

func (s *Service) CreateQRLogin(ctx context.Context, sourceID, loginType string) (*model.QRLoginSession, error) {
	source, ok := s.findSource(sourceID)
	if !ok {
		return nil, osErrSourceNotFound(sourceID)
	}
	capability := s.capabilityFor(source)
	if !capability.QRLogin {
		return nil, ErrLoginUnsupported
	}
	rt, err := s.beginSourceCall(ctx, source.ID)
	if err != nil {
		return nil, err
	}
	session, err := runWithContext(ctx, func() (*model.QRLoginSession, error) {
		if provider, ok := source.Provider.(QRLoginProvider); ok {
			return provider.CreateQRLogin()
		}
		switch source.ID {
		case "netease":
			return netease.CreateQRLogin()
		case "qq":
			if strings.EqualFold(strings.TrimSpace(loginType), "wx") || strings.EqualFold(strings.TrimSpace(loginType), "wechat") {
				return qq.CreateWXQRLogin()
			}
			return qq.CreateQRLogin()
		case "kugou":
			return kugou.CreateQRLogin()
		case "bilibili":
			return bilibili.CreateQRLogin()
		default:
			return nil, ErrLoginUnsupported
		}
	})
	rt.end()
	s.noteSourceOutcome(source.ID, err)
	s.recordStatus(source.ID, err)
	return session, err
}

func (s *Service) CheckQRLogin(ctx context.Context, sourceID, key, loginType string) (*model.QRLoginResult, error) {
	source, ok := s.findSource(sourceID)
	if !ok {
		return nil, osErrSourceNotFound(sourceID)
	}
	capability := s.capabilityFor(source)
	if !capability.QRLogin {
		return nil, ErrLoginUnsupported
	}
	key = strings.TrimSpace(key)
	if key == "" {
		return nil, errors.New("login key is required")
	}
	rt, err := s.beginSourceCall(ctx, source.ID)
	if err != nil {
		return nil, err
	}
	result, err := runWithContext(ctx, func() (*model.QRLoginResult, error) {
		if provider, ok := source.Provider.(QRLoginProvider); ok {
			return provider.CheckQRLogin(key)
		}
		switch source.ID {
		case "netease":
			return netease.CheckQRLogin(key)
		case "qq":
			if strings.EqualFold(strings.TrimSpace(loginType), "wx") || strings.EqualFold(strings.TrimSpace(loginType), "wechat") {
				return qq.CheckWXQRLogin(key)
			}
			return qq.CheckQRLogin(key)
		case "kugou":
			return kugou.CheckQRLogin(key)
		case "bilibili":
			return bilibili.CheckQRLogin(key)
		default:
			return nil, ErrLoginUnsupported
		}
	})
	rt.end()
	s.noteSourceOutcome(source.ID, err)
	s.recordStatus(source.ID, err)
	return result, err
}

func (s *Service) AccountStatus(ctx context.Context, sourceID, cookie string) (map[string]any, error) {
	source, ok := s.findSource(sourceID)
	if !ok {
		return nil, osErrSourceNotFound(sourceID)
	}
	cookie = strings.TrimSpace(cookie)
	status := map[string]any{
		"source":    source.ID,
		"hasCookie": cookie != "",
		"vip":       false,
		"checked":   false,
	}
	if cookie == "" {
		return status, nil
	}
	if provider, ok := source.Provider.(AccountStatusProvider); ok {
		rt, err := s.beginSourceCall(ctx, source.ID)
		if err != nil {
			return nil, err
		}
		vip, err := runWithContext(ctx, func() (bool, error) { return provider.IsVIP(cookie) })
		rt.end()
		s.noteSourceOutcome(source.ID, err)
		s.recordStatus(source.ID, err)
		if err != nil {
			return nil, err
		}
		status["vip"] = vip
		status["checked"] = true
		return status, nil
	}
	client, ok := s.nativeClient(source, cookie)
	if !ok {
		return status, nil
	}
	type vipChecker interface {
		IsVipAccount() (bool, error)
	}
	vc, ok := client.(vipChecker)
	if !ok {
		return status, nil
	}
	rt, err := s.beginSourceCall(ctx, source.ID)
	if err != nil {
		return nil, err
	}
	vip, err := runWithContext(ctx, func() (bool, error) { return vc.IsVipAccount() })
	rt.end()
	s.noteSourceOutcome(source.ID, err)
	s.recordStatus(source.ID, err)
	if err != nil {
		return nil, err
	}
	status["vip"] = vip
	status["checked"] = true
	return status, nil
}
