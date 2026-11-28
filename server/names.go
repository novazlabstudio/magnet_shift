package main

import (
	"strings"
	"unicode/utf8"
)

// Oyuncu adı kuralları: 3–16 karakter; Latin harfler + Türkçe harfler, rakam, boşluk, '-' ve '_'.
// Benzersizlik büyük/küçük harf ve Türkçe harf farkı gözetmeden (nameKey) sağlanır.

const nameMin, nameMax = 3, 16

const trLetters = "ÇĞİÖŞÜçğıöşü"

func allowedRune(r rune) bool {
	switch {
	case r >= 'a' && r <= 'z', r >= 'A' && r <= 'Z', r >= '0' && r <= '9':
		return true
	case r == ' ' || r == '-' || r == '_':
		return true
	}
	return strings.ContainsRune(trLetters, r)
}

var foldMap = map[rune]rune{
	'ç': 'c', 'Ç': 'c', 'ğ': 'g', 'Ğ': 'g', 'ı': 'i', 'I': 'i', 'İ': 'i', 'ö': 'o', 'Ö': 'o',
	'ş': 's', 'Ş': 's', 'ü': 'u', 'Ü': 'u',
}

// nameKey: benzersizlik anahtarı (küçük harf, Türkçe harfler sadeleştirilmiş).
func nameKey(name string) string {
	var b strings.Builder
	for _, r := range name {
		if f, ok := foldMap[r]; ok {
			r = f
		} else if r >= 'A' && r <= 'Z' {
			r += 'a' - 'A'
		}
		b.WriteRune(r)
	}
	return b.String()
}

var leetMap = map[rune]rune{'0': 'o', '1': 'i', '3': 'e', '4': 'a', '5': 's', '7': 't', '8': 'b', '9': 'g'}

// filterForm: küfür denetimi için harf dışı her şey atılır, rakam-harf benzerlikleri harfe çevrilir.
func filterForm(name string) (joined string, tokens []string) {
	var cur, all strings.Builder
	flush := func() {
		if cur.Len() > 0 {
			tokens = append(tokens, cur.String())
			cur.Reset()
		}
	}
	for _, r := range nameKey(name) {
		if l, ok := leetMap[r]; ok {
			r = l
		}
		if r >= 'a' && r <= 'z' {
			cur.WriteRune(r)
			all.WriteRune(r)
		} else {
			flush()
		}
	}
	flush()
	return all.String(), tokens
}

// Adın herhangi bir yerinde geçmesi yeterli olan kelimeler (masum kelimelerin içinde geçmeyecek kadar uzun).
var badSubstrings = []string{
	"orospu", "oruspu", "orosbu", "siktir", "sikis", "sikik", "sikim", "sikiy", "sikti", "yarrak", "yarak",
	"amcik", "aminako", "aminakoy", "gotveren", "gotun", "ibne", "pezevenk", "kahpe", "kaltak",
	"serefsiz", "gavat", "pust", "yavsak", "dalyarak", "sikerim", "sokarim", "kancik", "anani", "ananin",
	"bacini", "godos", "pic kurusu", "fuck", "shit", "bitch", "cunt", "nigger", "nigga", "faggot", "whore",
	"slut", "pussy", "asshole", "bastard", "rapist", "nazi", "hitler", "porn", "dildo", "penis", "vagina",
	"cock", "dick", "boob", "tits", "sperm",
}

// Ancak tek başına bir kelime olduğunda yasak olan kısa kelimeler.
var badTokens = []string{"amk", "aq", "mk", "oc", "pic", "sik", "got", "am", "ami", "amq", "sex", "fu", "wtf", "ass", "kys", "anal"}

// Sistem adlarına benzeyen ve oyuncunun seçemeyeceği adlar.
var reservedSubstrings = []string{"admin", "moderator", "novazlab", "magnetshift", "dronestrike", "gokakini", "yonetici", "destek", "support", "official", "resmi"}

// checkName: "" = uygun; aksi hâlde hata kodu: invalid, reserved, profane.
func checkName(name string) string {
	n := utf8.RuneCountInString(name)
	if n < nameMin || n > nameMax {
		return "invalid"
	}
	if strings.TrimSpace(name) != name || strings.Contains(name, "  ") {
		return "invalid"
	}
	letters := 0
	for _, r := range name {
		if !allowedRune(r) {
			return "invalid"
		}
		if r != ' ' && r != '-' && r != '_' && !(r >= '0' && r <= '9') {
			letters++
		}
	}
	if letters < 2 {
		return "invalid"
	}
	key := nameKey(name)
	// Otomatik adlar (Player-12345) yalnızca sunucu tarafından verilir.
	if strings.HasPrefix(key, "player-") || strings.HasPrefix(key, "player_") || strings.HasPrefix(key, "player ") {
		rest := key[7:]
		digits := rest != ""
		for _, r := range rest {
			if r < '0' || r > '9' {
				digits = false
			}
		}
		if digits {
			return "reserved"
		}
	}
	joined, tokens := filterForm(name)
	for _, s := range reservedSubstrings {
		if strings.Contains(joined, s) {
			return "reserved"
		}
	}
	for _, s := range badSubstrings {
		if containsBad(joined, strings.ReplaceAll(s, " ", "")) {
			return "profane"
		}
	}
	for _, t := range tokens {
		for _, b := range badTokens {
			if t == b {
				return "profane"
			}
		}
	}
	return ""
}

// containsBad: "sik..." kelimeleri "ışık" (isik...) içinde geçebildiğinden, önünde 'i' olan geçişler sayılmaz.
func containsBad(joined, word string) bool {
	from := 0
	for {
		i := strings.Index(joined[from:], word)
		if i < 0 {
			return false
		}
		i += from
		if !(strings.HasPrefix(word, "sik") && i > 0 && joined[i-1] == 'i') {
			return true
		}
		from = i + 1
	}
}
