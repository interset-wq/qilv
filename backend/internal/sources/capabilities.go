package sources

// OnlineNotice is shown to users before online playback/download is enabled.
const OnlineNotice = "在线搜索使用 music-lib 与第三方音源接口。" +
	"启用在线播放与下载后，请仅用于你有权访问的内容，并遵守音源服务条款与当地法律。" +
	"栖律不会绕过 DRM 或抓取未授权内容，也不会把音源 Cookie 写入数据库。"

// Capability describes one source's verified feature surface and the limits
// users must understand before using it.
type Capability struct {
	ID             string   `json:"id"`
	Name           string   `json:"name"`
	Search         bool     `json:"search"`
	Metadata       bool     `json:"metadata"`
	Stream         bool     `json:"stream"`
	Download       bool     `json:"download"`
	Lyrics         bool     `json:"lyrics"`
	ParseLink      bool     `json:"parseLink"`
	SearchAlbum    bool     `json:"searchAlbum"`
	SearchPlaylist bool     `json:"searchPlaylist"`
	Album          bool     `json:"album"`
	Playlist       bool     `json:"playlist"`
	Ranking        bool     `json:"ranking"`
	HotSongs       bool     `json:"hotSongs"`
	Category       bool     `json:"category"`
	Recommended    bool     `json:"recommended"`
	UserPlaylist   bool     `json:"userPlaylist"`
	QRLogin        bool     `json:"qrLogin"`
	AccountStatus  bool     `json:"accountStatus"`
	PreviewOnly    bool     `json:"previewOnly"`
	Login          string   `json:"login"`
	Region         string   `json:"region"`
	RateLimit      string   `json:"rateLimit"`
	Authorization  string   `json:"authorization"`
	Notes          []string `json:"notes,omitempty"`
}

// SourceStatus is the last observed reachability of a provider.
type SourceStatus struct {
	State         string `json:"state"`
	LastError     string `json:"lastError,omitempty"`
	CheckedAt     string `json:"checkedAt,omitempty"`
	CooldownUntil string `json:"cooldownUntil,omitempty"`
}

// SourceInfo is the public shape returned by the capability API.
type SourceInfo struct {
	ID           string       `json:"id"`
	Name         string       `json:"name"`
	Search       bool         `json:"search"`
	Capabilities Capability   `json:"capabilities"`
	Status       SourceStatus `json:"status"`
}

const (
	authorizationNote = "通过 music-lib 访问第三方非官方音源接口。请仅用于你有权访问的内容，" +
		"并遵守音源服务条款与当地法律。不提供 DRM 绕过或未授权抓取。"
	rateLimitNote = "仅供交互式日常使用。音源接口可能随时限流、变更或拒绝请求。"
	regionNote    = "可用性取决于音源账号与地区规则；音源可能因地区原因拒绝播放某首曲目。"
)

func defaultCapabilities() map[string]Capability {
	return map[string]Capability{
		"netease": {
			ID: "netease", Name: "网易云音乐",
			Search: true, Metadata: true, Stream: true, Download: true, Lyrics: true,
			ParseLink: true, SearchAlbum: true, SearchPlaylist: true,
			Album: true, Playlist: true, Ranking: true, HotSongs: true,
			Category: true, Recommended: true,
			UserPlaylist: true, QRLogin: true, AccountStatus: true,
			Login:         "cookie-optional",
			Region:        regionNote,
			RateLimit:     rateLimitNote,
			Authorization: authorizationNote,
			Notes: []string{
				"支持匿名搜索与元数据读取；部分曲目和音质需要登录或会员权益。",
				"无损与会员音质由音源实时探测，可能因单曲权限而被拒绝。",
			},
		},
		"qq": {
			ID: "qq", Name: "QQ 音乐",
			Search: true, Metadata: true, Stream: true, Download: true, Lyrics: true,
			ParseLink: true, SearchAlbum: true, SearchPlaylist: true,
			Album: true, Playlist: true, Ranking: true, HotSongs: true,
			Category: true, Recommended: true,
			UserPlaylist: true, QRLogin: true, AccountStatus: true,
			Login:         "cookie-optional",
			Region:        regionNote,
			RateLimit:     rateLimitNote,
			Authorization: authorizationNote,
			Notes: []string{
				"免费曲目可通过 music-lib 匿名播放和下载。",
				"VIP 曲目、高品质音质及部分音质探测需要配置 QQ 音乐 Cookie，且账号需具备对应权益。",
			},
		},
		"kugou": {
			ID: "kugou", Name: "酷狗音乐",
			Search: true, Metadata: true, Stream: true, Download: true, Lyrics: true,
			ParseLink: true, SearchAlbum: true, SearchPlaylist: true,
			Album: true, Playlist: true, Ranking: true, HotSongs: true,
			Category: true, Recommended: true,
			UserPlaylist: true, QRLogin: true, AccountStatus: true,
			Login:         "cookie-optional",
			Region:        regionNote,
			RateLimit:     rateLimitNote,
			Authorization: authorizationNote,
			Notes: []string{
				"较高音质和 VIP 音质取决于曲目权限与账号 Cookie，不同曲目的可用音质可能不同。",
			},
		},
		"kuwo": {
			ID: "kuwo", Name: "酷我音乐",
			Search: true, Metadata: true, Stream: true, Download: true, Lyrics: true,
			ParseLink: true, SearchAlbum: true, SearchPlaylist: true,
			Album: true, Playlist: true, Ranking: true, HotSongs: true,
			Category: true, Recommended: true,
			Login:         "cookie-optional",
			Region:        regionNote,
			RateLimit:     rateLimitNote,
			Authorization: authorizationNote,
			Notes: []string{
				"无损与 VIP 音质取决于账号权益；所选音质都会按曲目逐一校验。",
				"当前版本的 music-lib 未提供酷我账号歌单与扫码登录。",
			},
		},
		"migu": {
			ID: "migu", Name: "咪咕音乐",
			Search: true, Metadata: true, Stream: true, Download: true, Lyrics: true,
			ParseLink: true, SearchAlbum: true, SearchPlaylist: true,
			Album: true, Playlist: true, Ranking: true, HotSongs: true,
			Category:      true,
			Login:         "cookie-optional",
			Region:        regionNote,
			RateLimit:     rateLimitNote,
			Authorization: authorizationNote,
			Notes: []string{
				"曲库、歌词与播放地址由 music-lib 提供，可用性可能因曲目和地区而异。",
				"较高音质取决于音源返回结果与账号权益。",
			},
		},
		"qianqian": {
			ID: "qianqian", Name: "千千音乐",
			Search: true, Metadata: true, Stream: true, Download: true, Lyrics: true,
			ParseLink: true, SearchAlbum: true, SearchPlaylist: true,
			Album: true, Playlist: true,
			Category:      true,
			Login:         "cookie-optional",
			Region:        regionNote,
			RateLimit:     rateLimitNote,
			Authorization: authorizationNote,
			Notes: []string{
				"曲库与播放地址由 music-lib 提供，部分接口可能不稳定。",
				"music-lib 未提供千千音乐的榜单、热歌、推荐歌单、账号歌单与扫码登录；上游的歌单搜索可能不稳定。",
			},
		},
		"jamendo": {
			ID: "jamendo", Name: "Jamendo",
			Search: true, Metadata: true, Stream: true, Download: true, Lyrics: true,
			ParseLink: true, SearchAlbum: true, SearchPlaylist: true,
			Album: true, Playlist: true,
			Login:         "none",
			Region:        "可用性取决于 Jamendo 曲库和网络连接情况。",
			RateLimit:     rateLimitNote,
			Authorization: "通过 music-lib 使用 Jamendo 公共曲库。下载或再利用音频前，请遵守每首曲目的 Jamendo 授权条款。",
			Notes: []string{
				"Jamendo 主要收录独立音乐与知识共享授权曲目，曲目可用性和元数据与商业音源不同。",
				"music-lib 未提供 Jamendo 的榜单、热歌、分类与账号歌单；上游的歌单搜索行为可能不稳定。",
			},
		},
		"fivesing": {
			ID: "fivesing", Name: "5sing",
			Search: true, Metadata: true, Stream: true, Download: true, Lyrics: true,
			ParseLink: true, SearchPlaylist: true,
			Playlist:      true,
			Login:         "cookie-optional",
			Region:        regionNote,
			RateLimit:     rateLimitNote,
			Authorization: authorizationNote,
			Notes: []string{
				"通过 music-lib 提供社区/原创音乐曲库，部分曲目的音质选项有限。",
				"music-lib 未提供 5sing 的专辑、榜单、分类与账号歌单；不支持的操作会返回明确提示。",
			},
		},
		"bilibili": {
			ID: "bilibili", Name: "Bilibili",
			Search: true, Metadata: true, Stream: true, Download: true, Lyrics: true,
			ParseLink: true, SearchPlaylist: true,
			Playlist: true,
			QRLogin:  true, AccountStatus: true,
			Login:         "cookie-optional",
			Region:        regionNote,
			RateLimit:     rateLimitNote,
			Authorization: authorizationNote,
			Notes: []string{
				"音频通过 music-lib 从 Bilibili 音乐/视频接口解析，可用性取决于源视频与账号权限。",
				"music-lib 未提供 Bilibili 的专辑、榜单、热歌、分类与账号歌单；部分内容可能需要登录、会员或受地区限制。",
			},
		},
		"joox": {
			ID: "joox", Name: "JOOX",
			Search: true, Metadata: true, Stream: true, Download: true, Lyrics: true,
			ParseLink: true, SearchAlbum: true, SearchPlaylist: true,
			Album: true, Playlist: true,
			Category:      true,
			Login:         "cookie-optional",
			Region:        regionNote,
			RateLimit:     rateLimitNote,
			Authorization: authorizationNote,
			Notes: []string{
				"曲库、歌词、专辑、歌单、分类与播放地址由 music-lib 提供，可用性可能因曲目和地区而异。",
				"当前版本的 music-lib 未提供 JOOX 的榜单、热歌、推荐、账号歌单与扫码登录。",
			},
		},
		"soda": {
			ID: "soda", Name: "汽水音乐",
			Search: true, Metadata: true, Stream: true, Download: false, Lyrics: true,
			ParseLink: true, SearchAlbum: true, SearchPlaylist: true,
			Album: true, Playlist: true, Ranking: true, HotSongs: true,
			Category: true, UserPlaylist: true,
			PreviewOnly:   true,
			Login:         "cookie-optional",
			Region:        regionNote,
			RateLimit:     rateLimitNote,
			Authorization: authorizationNote,
			Notes: []string{
				"预览优先：栖律通过 music-lib 提供元数据、搜索、榜单、歌单、专辑、分类、账号歌单、歌词与授权试听播放。",
				"完整曲目需要 music-lib 配置音源签名支持（Cookie 和/或签名器）。栖律不提供不稳定的扫码登录，也不绕过音源保护。",
			},
		},
		"apple": {
			ID: "apple", Name: "Apple Music",
			Search: true, Metadata: true, Stream: true, Download: false, Lyrics: true,
			ParseLink: true, SearchAlbum: true, SearchPlaylist: true,
			Album: true, Playlist: true, Ranking: true, HotSongs: true,
			Category:      true,
			PreviewOnly:   true,
			Login:         "cookie-optional",
			Region:        "曲库/试听可用性取决于 Apple 商店与账号所在地区。",
			RateLimit:     rateLimitNote,
			Authorization: authorizationNote,
			Notes: []string{
				"仅支持试听：栖律仅提供元数据、搜索、榜单、歌单、专辑、歌词与授权的 30–90 秒试听播放。",
				"有意不支持完整音质播放、下载与 DRM 绕过。",
			},
		},
		"spotify": {
			ID: "spotify", Name: "Spotify",
			Search: true, Metadata: true, Stream: true, Download: false, Lyrics: true,
			ParseLink: true, SearchAlbum: true, SearchPlaylist: true,
			Album: true, Playlist: true, Ranking: true, HotSongs: true,
			Category: true, Recommended: true, UserPlaylist: true,
			PreviewOnly:   true,
			Login:         "cookie-optional",
			Region:        "曲库/试听可用性取决于 Spotify 市场与账号所在地区。",
			RateLimit:     rateLimitNote,
			Authorization: authorizationNote,
			Notes: []string{
				"仅支持试听：栖律仅提供元数据、搜索、榜单、歌单、专辑、歌词与授权试听播放。",
				"有意不支持完整音质播放、下载与 DRM 绕过。当 music-lib 要求时，请在音源设置中配置 Spotify 凭据或令牌。",
			},
		},
	}
}

func minimalCapability(source Source) Capability {
	capability := Capability{
		ID:            source.ID,
		Name:          source.Name,
		Search:        source.Search != nil || source.Provider != nil,
		Metadata:      source.Provider != nil,
		Stream:        source.Provider != nil,
		Download:      source.Provider != nil,
		Lyrics:        source.Provider != nil,
		Login:         "none",
		Region:        "遵循音源自身的使用规则。",
		RateLimit:     rateLimitNote,
		Authorization: authorizationNote,
	}
	if source.Capabilities != nil {
		capability = *source.Capabilities
		if capability.ID == "" {
			capability.ID = source.ID
		}
		if capability.Name == "" {
			capability.Name = source.Name
		}
	}
	return capability
}
