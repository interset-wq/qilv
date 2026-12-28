package sources

// OnlineNotice is shown to users before online playback/download is enabled.
const OnlineNotice = "Online search uses music-lib and third-party provider endpoints. " +
	"Enable online playback/download only for content you are authorized to access, " +
	"and comply with provider terms and local law. QILV does not bypass DRM or scrape " +
	"providers, and it never stores provider cookies in its database."

// Capability describes one source's verified feature surface and the limits
// users must understand before using it.
type Capability struct {
	ID            string   `json:"id"`
	Name          string   `json:"name"`
	Search        bool     `json:"search"`
	Metadata      bool     `json:"metadata"`
	Stream        bool     `json:"stream"`
	Download      bool     `json:"download"`
	Lyrics        bool     `json:"lyrics"`
	ParseLink     bool     `json:"parseLink"`
	Album         bool     `json:"album"`
	Playlist      bool     `json:"playlist"`
	Ranking       bool     `json:"ranking"`
	Category      bool     `json:"category"`
	UserPlaylist  bool     `json:"userPlaylist"`
	QRLogin       bool     `json:"qrLogin"`
	AccountStatus bool     `json:"accountStatus"`
	PreviewOnly   bool     `json:"previewOnly"`
	Login         string   `json:"login"`
	Region        string   `json:"region"`
	RateLimit     string   `json:"rateLimit"`
	Authorization string   `json:"authorization"`
	Notes         []string `json:"notes,omitempty"`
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
			Login:         "cookie-optional",
			Region:        regionNote,
			RateLimit:     rateLimitNote,
			Authorization: authorizationNote,
			Notes: []string{
				"Lossless and VIP quality tiers depend on account entitlement; every selected quality is validated per track.",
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
