package main

import (
	"fmt"
	"time"
)

// Dönemler Türkiye saatine (UTC+3) göre gece 00:00'da biter. Hafta pazartesi başlar.
// Oyundaki Daily Challenge günü de aynı saatte değişir (RunMode.CHALLENGE_UTC_OFFSET = +3 sa).
// Anahtarlar (pkey) aynı dönem türünde alfabetik sıra = zaman sırası olacak biçimde yazılır.

var Periods = []string{"day", "week", "month", "quarter"}

var trLoc = func() *time.Location {
	if l, err := time.LoadLocation("Europe/Istanbul"); err == nil {
		return l
	}
	return time.FixedZone("TRT", 3*3600)
}()

func validPeriod(p string) bool {
	for _, x := range Periods {
		if x == p {
			return true
		}
	}
	return false
}

func validBoard(b string) bool { _, ok := BoardDefs[b]; return ok }

// boardHas: bu sıralama bu dönemde açık mı (Daily Challenge yalnızca günlük)
func boardHas(b, p string) bool {
	for _, x := range BoardDefs[b].Periods {
		if x == p {
			return true
		}
	}
	return false
}

// periodStart: t anını içeren dönemin başlangıcı (Türkiye saati).
func periodStart(p string, t time.Time) time.Time {
	l := t.In(trLoc)
	day := time.Date(l.Year(), l.Month(), l.Day(), 0, 0, 0, 0, trLoc)
	switch p {
	case "day":
		return day
	case "week":
		wd := int(day.Weekday()+6) % 7 // pazartesi = 0
		return day.AddDate(0, 0, -wd)
	case "month":
		return time.Date(l.Year(), l.Month(), 1, 0, 0, 0, 0, trLoc)
	case "quarter":
		q := (int(l.Month()) - 1) / 3
		return time.Date(l.Year(), time.Month(q*3+1), 1, 0, 0, 0, 0, trLoc)
	}
	panic("bilinmeyen dönem: " + p)
}

func periodEnd(p string, t time.Time) time.Time {
	s := periodStart(p, t)
	switch p {
	case "day":
		return s.AddDate(0, 0, 1)
	case "week":
		return s.AddDate(0, 0, 7)
	case "month":
		return s.AddDate(0, 1, 0)
	default:
		return s.AddDate(0, 3, 0)
	}
}

func periodKey(p string, t time.Time) string {
	s := periodStart(p, t)
	switch p {
	case "day":
		return s.Format("2006-01-02")
	case "week":
		y, w := s.ISOWeek()
		return fmt.Sprintf("%04d-W%02d", y, w)
	case "month":
		return s.Format("2006-01")
	default:
		return fmt.Sprintf("%04d-Q%d", s.Year(), (int(s.Month())-1)/3+1)
	}
}

// prevKey: bir önceki dönemin anahtarı.
func prevKey(p string, t time.Time) string {
	return periodKey(p, periodStart(p, t).Add(-time.Hour))
}
