package sources

import (
	"encoding/json"
	"fmt"
	"net/url"
	"strconv"
	"strings"

	"github.com/guohuiyuan/music-lib/model"
	"github.com/guohuiyuan/music-lib/netease"
	"github.com/guohuiyuan/music-lib/utils"
)

// music-lib v1.1.2 still searches NetEase through the retired linux/forward
// endpoint, which now responds with HTTP 403. Upstream main has already moved
// to the EAPI cloudsearch route, but that change is not part of a tagged
// release yet. Keep the search calls here so QILV stays usable until the
// dependency can be upgraded.
var neteaseCloudSearchEndpoint = "https://interface3.music.163.com/eapi/cloudsearch/pc"

func neteaseCloudSearch(keyword string, searchType, limit int, cookie string) ([]byte, error) {
	payload, err := json.Marshal(map[string]any{
		"s":      keyword,
		"type":   searchType,
		"offset": 0,
		"limit":  limit,
	})
	if err != nil {
		return nil, err
	}
	form := url.Values{}
	form.Set("params", netease.EncryptEApi(neteaseCloudSearchEndpoint, string(payload)))
	headers := []utils.RequestOption{
		utils.WithHeader("Referer", "https://music.163.com/"),
		utils.WithHeader("Content-Type", "application/x-www-form-urlencoded"),
		utils.WithRandomIPHeader(),
	}
	if trimmed := strings.TrimSpace(cookie); trimmed != "" {
		headers = append(headers, utils.WithHeader("Cookie", trimmed))
	}
	body, err := utils.Post(
		neteaseCloudSearchEndpoint,
		strings.NewReader(form.Encode()),
		headers...,
	)
	if err != nil {
		return nil, err
	}
	var envelope struct {
		Code    int    `json:"code"`
		Message string `json:"message"`
	}
	if err := json.Unmarshal(body, &envelope); err != nil {
		return nil, fmt.Errorf("netease search payload parse error: %w", err)
	}
	if envelope.Code != 200 {
		if envelope.Message != "" {
			return nil, fmt.Errorf("netease api error code %d: %s", envelope.Code, envelope.Message)
		}
		return nil, fmt.Errorf("netease api error code: %d", envelope.Code)
	}
	return body, nil
}

func (a *neteaseAdapter) search(query, cookie string) ([]model.Song, error) {
	body, err := neteaseCloudSearch(query, 1, 10, cookie)
	if err != nil {
		return nil, err
	}
	return parseNeteaseSongSearch(body)
}

// SearchAlbum implements AlbumSearchProvider so collection search bypasses
// the retired music-lib cloudSearch endpoint as well.
func (a *neteaseAdapter) SearchAlbum(query, cookie string) ([]model.Playlist, error) {
	body, err := neteaseCloudSearch(query, 10, 10, cookie)
	if err != nil {
		return nil, err
	}
	return parseNeteaseAlbumSearch(body)
}

// SearchPlaylist implements PlaylistSearchProvider for the same reason.
func (a *neteaseAdapter) SearchPlaylist(query, cookie string) ([]model.Playlist, error) {
	body, err := neteaseCloudSearch(query, 1000, 10, cookie)
	if err != nil {
		return nil, err
	}
	return parseNeteasePlaylistSearch(body)
}

func parseNeteaseSongSearch(body []byte) ([]model.Song, error) {
	var resp struct {
		Result struct {
			Songs []struct {
				ID   int    `json:"id"`
				Name string `json:"name"`
				Ar   []struct {
					Name string `json:"name"`
				} `json:"ar"`
				Al struct {
					Name   string `json:"name"`
					PicURL string `json:"picUrl"`
				} `json:"al"`
				Dt        int `json:"dt"`
				Privilege struct {
					Fl int `json:"fl"`
				} `json:"privilege"`
				H struct {
					Size int64 `json:"size"`
				} `json:"h"`
				M struct {
					Size int64 `json:"size"`
				} `json:"m"`
				L struct {
					Size int64 `json:"size"`
				} `json:"l"`
			} `json:"songs"`
		} `json:"result"`
	}
	if err := json.Unmarshal(body, &resp); err != nil {
		return nil, fmt.Errorf("netease json parse error: %w", err)
	}
	songs := make([]model.Song, 0, len(resp.Result.Songs))
	for _, item := range resp.Result.Songs {
		var size int64
		switch {
		case item.Privilege.Fl >= 320000 && item.H.Size > 0:
			size = item.H.Size
		case item.Privilege.Fl >= 192000 && item.M.Size > 0:
			size = item.M.Size
		case item.L.Size > 0:
			size = item.L.Size
		case item.M.Size > 0:
			size = item.M.Size
		default:
			size = item.H.Size
		}
		duration := item.Dt / 1000
		bitrate := 128
		if duration > 0 && size > 0 {
			bitrate = int(size * 8 / 1000 / int64(duration))
		}
		artistNames := make([]string, 0, len(item.Ar))
		for _, artist := range item.Ar {
			if artist.Name != "" {
				artistNames = append(artistNames, artist.Name)
			}
		}
		songs = append(songs, model.Song{
			Source:   "netease",
			ID:       strconv.Itoa(item.ID),
			Name:     item.Name,
			Artist:   strings.Join(artistNames, "、"),
			Album:    item.Al.Name,
			Duration: duration,
			Size:     size,
			Bitrate:  bitrate,
			Cover:    item.Al.PicURL,
			Link:     fmt.Sprintf("https://music.163.com/#/song?id=%d", item.ID),
			Extra: map[string]string{
				"song_id": strconv.Itoa(item.ID),
			},
		})
	}
	return songs, nil
}

func parseNeteaseAlbumSearch(body []byte) ([]model.Playlist, error) {
	var resp struct {
		Result struct {
			Albums []struct {
				ID          int    `json:"id"`
				Name        string `json:"name"`
				PicURL      string `json:"picUrl"`
				Size        int    `json:"size"`
				Company     string `json:"company"`
				Description string `json:"description"`
				BriefDesc   string `json:"briefDesc"`
				PublishTime int64  `json:"publishTime"`
				Artist      struct {
					Name string `json:"name"`
				} `json:"artist"`
				Artists []struct {
					Name string `json:"name"`
				} `json:"artists"`
			} `json:"albums"`
		} `json:"result"`
	}
	if err := json.Unmarshal(body, &resp); err != nil {
		return nil, fmt.Errorf("netease album json parse error: %w", err)
	}
	albums := make([]model.Playlist, 0, len(resp.Result.Albums))
	for _, item := range resp.Result.Albums {
		artistName := item.Artist.Name
		if artistName == "" && len(item.Artists) > 0 {
			names := make([]string, 0, len(item.Artists))
			for _, artist := range item.Artists {
				if artist.Name != "" {
					names = append(names, artist.Name)
				}
			}
			artistName = strings.Join(names, ", ")
		}
		description := item.Description
		if description == "" {
			description = item.BriefDesc
		}
		albums = append(albums, model.Playlist{
			Source:      "netease",
			ID:          strconv.Itoa(item.ID),
			Name:        item.Name,
			Cover:       item.PicURL,
			TrackCount:  item.Size,
			Creator:     artistName,
			Description: description,
			Link:        fmt.Sprintf("https://music.163.com/#/album?id=%d", item.ID),
			Extra: map[string]string{
				"type":         "album",
				"company":      item.Company,
				"publish_time": strconv.FormatInt(item.PublishTime, 10),
			},
		})
	}
	return albums, nil
}

func parseNeteasePlaylistSearch(body []byte) ([]model.Playlist, error) {
	var resp struct {
		Result struct {
			Playlists []struct {
				ID          int64  `json:"id"`
				Name        string `json:"name"`
				CoverImgURL string `json:"coverImgUrl"`
				Creator     struct {
					Nickname string `json:"nickname"`
				} `json:"creator"`
				TrackCount  int    `json:"trackCount"`
				PlayCount   int    `json:"playCount"`
				Description string `json:"description"`
			} `json:"playlists"`
		} `json:"result"`
	}
	if err := json.Unmarshal(body, &resp); err != nil {
		return nil, fmt.Errorf("netease playlist json parse error: %w", err)
	}
	playlists := make([]model.Playlist, 0, len(resp.Result.Playlists))
	for _, item := range resp.Result.Playlists {
		playlists = append(playlists, model.Playlist{
			Source:      "netease",
			ID:          strconv.FormatInt(item.ID, 10),
			Name:        item.Name,
			Cover:       item.CoverImgURL,
			TrackCount:  item.TrackCount,
			PlayCount:   item.PlayCount,
			Creator:     item.Creator.Nickname,
			Description: item.Description,
			Link:        fmt.Sprintf("https://music.163.com/#/playlist?id=%d", item.ID),
		})
	}
	return playlists, nil
}

var (
	_ AlbumSearchProvider    = (*neteaseAdapter)(nil)
	_ PlaylistSearchProvider = (*neteaseAdapter)(nil)
)
