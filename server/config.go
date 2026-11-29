package main

import "os"

// Sıralamalar. Her biri kendi dönemlerinde (günlük/haftalık/aylık/çeyreklik) ayrı ayrı tutulur;
// oyuncu başına dönem içindeki EN İYİ sonuç geçerlidir.
type BoardDef struct {
	Asc        bool     // true: küçük değer daha iyi (süre)
	Periods    []string // bu sıralamanın açık olduğu dönemler
	SumByLevel bool     // true: değer = dönemde level başına en iyi sonuçların toplamı
}

var BoardDefs = map[string]BoardDef{
	// değer: dönemde her level'in en iyi puanının TOPLAMI (level puanı = 100 + 10×coin + 3 yıldızda 50)
	"campaign": {Periods: Periods, SumByLevel: true},
	"dash":     {Periods: Periods}, // değer: Polarity Dash mesafesi (metre)
	"vortex":   {Periods: Periods}, // değer: Magnet Vortex puanı
}

var BoardNames = []string{"campaign", "dash", "vortex"}

// Ödüller: dönem bitince her sıralamanın ilk 3'üne coin (+ altın/gümüş/bronz rozet).
// Mağaza fiyatları 60–400 coin; ödüller ekonomiyi bozmayacak ölçüde.
var RewardCoins = map[string][3]int{
	"day":     {40, 25, 15},
	"week":    {120, 80, 50},
	"month":   {300, 200, 120},
	"quarter": {800, 500, 300},
}

const (
	BoardLimit = 50
	// Ödül dağıtılması için sıralamada en az bu kadar oyuncu olmalı (tek başına oynayan herkes 1. olmasın).
	MinPlayersForReward = 3
	// Oyuncu başına saatte en fazla bu kadar sonuç sayılır.
	MaxScoresPerHour = 90
	// Gönderilen sonucun zamanı (played_at) en fazla bu kadar eski olabilir (internet yokken bekletilen sonuçlar).
	MaxScoreAgeHours = 48
	// İki ad değişikliği arasındaki en kısa süre (saniye). Oyunda her değişiklik ödüllü reklam ister.
	RenameCooldownSec = 60
	// Bir IP adresinden saatte en fazla bu kadar yeni oyuncu.
	MaxRegistersPerIPHour = 20

	// Sınırlar (oyundaki tasarım değerlerinin üstünde, pay bırakılmış)
	CampaignMaxLevel      = 50
	CampaignMaxLevelScore = 700 // 100 + 10×coin (bir level'de en çok ~40 coin) + 50
	CampaignMinSec        = 2.0
	DashMaxMetersPerSec   = 18.0 // oyunda en yüksek hız 16 m/sn
	VortexMaxDuration     = 130.0
	VortexMaxScore        = 60000
	VortexSuspicious      = 20000
)

type Config struct {
	DatabaseURL string
	Listen      string // herkese açık API (Caddy arkasında): 127.0.0.1:8090
	AdminListen string // yalnızca sunucunun içinden: 127.0.0.1:8091
	SigningKey  string // oyundaki imza anahtarı (boşsa imza denetlenmez — yalnızca geliştirme)
	TrustProxy  bool   // Caddy arkasında: gerçek IP başlıktan okunur
}

func configFromEnv() Config {
	get := func(k, def string) string {
		if v := os.Getenv(k); v != "" {
			return v
		}
		return def
	}
	return Config{
		DatabaseURL: get("DATABASE_URL", ""),
		Listen:      get("LISTEN", "127.0.0.1:8090"),
		AdminListen: get("ADMIN_LISTEN", "127.0.0.1:8091"),
		SigningKey:  get("SIGNING_KEY", ""),
		TrustProxy:  get("TRUST_PROXY", "") == "1",
	}
}
