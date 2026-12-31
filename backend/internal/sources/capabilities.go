package sources

// OnlineNotice is shown to users before online playback/download is enabled.
const OnlineNotice = "Online search uses music-lib and third-party provider endpoints. " +
	"Enable online playback/download only for content you are authorized to access, " +
	"and comply with provider terms and local law. QILV does not bypass DRM or scrape " +
	"providers, and it never stores provider cookies in its database."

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
	authorizationNote = "Uses unofficial music-lib provider endpoints. Use only for content " +
		"you are authorized to access and follow provider terms and local law. No DRM bypass or unauthorized scraping."
	rateLimitNote = "Interactive use only. Provider endpoints may throttle, change, or block requests without notice."
	regionNote    = "Availability depends on provider account and region rules; a provider may reject a track for your region."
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
				"Anonymous search and metadata are supported; some tracks and quality tiers require login or membership entitlement.",
				"Lossless and VIP tiers are probed from the provider and may be rejected per track.",
			},
		},
		"qq": {
			ID: "qq", Name: "QQ 音乐",
			Search: true, Metadata: true, Stream: true, Download: true, Lyrics: true,
			ParseLink: true, SearchAlbum: true, SearchPlaylist: true,
			Album: true, Playlist: true, Ranking: true, HotSongs: true,
			Category: true, Recommended: true,
			UserPlaylist: true, QRLogin: true, AccountStatus: true,
			Login:         "cookie-required-for-stream",
			Region:        regionNote,
			RateLimit:     rateLimitNote,
			Authorization: authorizationNote,
			Notes: []string{
				"Search and metadata work anonymously, but music-lib reports no playable QQ stream tier without a QQ Music Cookie.",
				"Provide a Cookie in source settings before streaming or downloading; membership tracks still need account entitlement.",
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
				"Higher and VIP quality tiers depend on track privilege and account Cookie; per-track quality support varies.",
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
				"Lossless and VIP quality tiers depend on account entitlement; every selected quality is validated per track.",
				"music-lib does not expose account playlists or QR login for Kuwo in this version.",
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
				"Catalog, lyrics, and stream resolution are provided through music-lib; availability may vary by track and region.",
				"Higher quality tiers depend on provider response and account entitlement.",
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
				"Catalog and stream resolution are provided through music-lib; some endpoints may be unstable.",
				"music-lib reports no top lists, hot songs, recommended playlists, user playlists or QR login for Qianqian; playlist search can be inconsistent upstream.",
			},
		},
		"jamendo": {
			ID: "jamendo", Name: "Jamendo",
			Search: true, Metadata: true, Stream: true, Download: true, Lyrics: true,
			ParseLink: true, SearchAlbum: true, SearchPlaylist: true,
			Album: true, Playlist: true,
			Login:         "none",
			Region:        "Availability depends on Jamendo catalog and network access.",
			RateLimit:     rateLimitNote,
			Authorization: "Uses Jamendo's public catalog through music-lib. Respect Jamendo license terms for each track before downloading or reusing audio.",
			Notes: []string{
				"Jamendo focuses on independent/Creative Commons-licensed catalog; track availability and metadata differ from commercial providers.",
				"music-lib reports no charts, hot songs, categories or user playlists for Jamendo; playlist search behavior can be inconsistent upstream.",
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
				"Community/original-music catalog provided through music-lib; some tracks may have limited quality options.",
				"music-lib reports no album, chart, category or user playlist support for 5sing; unsupported actions return explicit errors.",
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
				"Audio is resolved through Bilibili's music/video endpoints via music-lib; availability depends on the source video and account permissions.",
				"music-lib reports no album, charts, hot songs, categories or user playlists for Bilibili; some content may require login, membership, or be region-restricted.",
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
				"Catalog, lyrics, albums, playlists, categories, and stream resolution are provided through music-lib; availability may vary by track and region.",
				"music-lib reports no rankings, hot songs, recommendations, user playlists, or QR login for JOOX in this version.",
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
				"Preview-first: QILV exposes metadata/search/rankings/playlists/albums/categories/user playlists/lyrics and authorized preview playback through music-lib.",
				"Full Soda tracks require provider signing support configured in music-lib (cookie and/or signer). QILV does not expose unstable QR login or bypass provider protections.",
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
			Region:        "Catalog/preview availability depends on Apple storefront and region.",
			RateLimit:     rateLimitNote,
			Authorization: authorizationNote,
			Notes: []string{
				"Preview-only: QILV exposes metadata/search/rankings/playlists/albums/lyrics and authorized 30-90s preview playback only.",
				"Full-quality streams/downloads and DRM bypass are intentionally not supported.",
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
			Region:        "Catalog/preview availability depends on Spotify market and account region.",
			RateLimit:     rateLimitNote,
			Authorization: authorizationNote,
			Notes: []string{
				"Preview-only: QILV exposes metadata/search/rankings/playlists/albums/lyrics and authorized preview playback only.",
				"Full-quality streams/downloads and DRM bypass are intentionally not supported. Configure Spotify credentials/token in source settings when required by music-lib.",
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
		Region:        "Provider rules apply.",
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
