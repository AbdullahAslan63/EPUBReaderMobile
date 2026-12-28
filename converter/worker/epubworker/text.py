"""Harf düzeyinde yardımcılar: Türkçe katlama, eski kodlama onarımı, Arapça."""

import re
import unicodedata
from collections import Counter

# Windows-1254 metni Latin-1 sanılınca ortaya çıkan harfler.
_LEGACY = str.maketrans("ýÝþÞðÐ", "ıİşŞğĞ")
_LEGACY_RE = re.compile("[ýÝþÞðÐ]")
_TURKISH_RE = re.compile("[ıİşŞğĞ]")

ARABIC = "\u0600-\u06ff\u0750-\u077f\u08a0-\u08ff\ufb50-\ufdff\ufe70-\ufeff"
ARABIC_RE = re.compile(f"[{ARABIC}]")
# Aradaki boşluk ve noktalama aynı sağdan sola parçaya girer.
ARABIC_SPAN_RE = re.compile(f"[{ARABIC}](?:[{ARABIC}\\s\\d،؛؟.,:()«»-]*[{ARABIC}])?")

_LOWER = str.maketrans("Iİ", "ıi")
_FOLD = str.maketrans("ıîâûüöşçğ", "iiauuoscg")
_LIGATURES = {
    "\ufb00": "ff",
    "\ufb01": "fi",
    "\ufb02": "fl",
    "\ufb03": "ffi",
    "\ufb04": "ffl",
}


def lower_tr(text):
    return text.translate(_LOWER).lower().replace("i\u0307", "i")


def fold(text):
    """Karşılaştırma anahtarı: yalnızca harf ve rakam, Türkçe farkları yok."""
    return "".join(c for c in lower_tr(text).translate(_FOLD) if c.isalnum())


def normalize_char(char):
    if char in _LIGATURES:
        return _LIGATURES[char]
    # Arapça sunum biçimleri temel harflere döner; arama ve yazı tipi böyle çalışır.
    if "\ufb50" <= char <= "\ufdff" or "\ufe70" <= char <= "\ufeff":
        return unicodedata.normalize("NFKC", char)
    if char == "\u00a0" or char == "\t":
        return " "
    return char


def is_legacy_turkish(text):
    """`ý þ ð` var ama `ı ş ğ` yoksa metin yanlış kod sayfasıyla yazılmıştır."""
    bad = len(_LEGACY_RE.findall(text))
    return bad >= 3 and bad > 4 * len(_TURKISH_RE.findall(text))


def fix_legacy(text):
    return text.translate(_LEGACY)


def garbage_ratio(text):
    """Okunamayan karakterlerin payı (özel alan, �, denetim karakterleri)."""
    letters = [c for c in text if not c.isspace()]
    if not letters:
        return 0.0
    bad = sum(
        1
        for c in letters
        if c == "\ufffd"
        or "\ue000" <= c <= "\uf8ff"
        or unicodedata.category(c) in ("Cc", "Cn", "Cs")
    )
    return bad / len(letters)


def arabic_ratio(text):
    letters = [c for c in text if c.isalpha()]
    if not letters:
        return 0.0
    return sum(1 for c in letters if ARABIC_RE.match(c)) / len(letters)


WORD_RE = re.compile(r"[^\W\d_]+(?:[-'’][^\W\d_]+)*")


def vocabulary(texts):
    """Belgenin kendi sözcükleri; satır sonu tiresi ve OCR düzeltmesi kullanır."""
    counts = Counter()
    for text in texts:
        for word in WORD_RE.findall(text):
            counts[lower_tr(word)] += 1
    return counts


_STOP = {
    "tr": {"ve", "bir", "bu", "da", "de", "için", "ile", "ne", "çok", "gibi", "daha", "o"},
    "en": {"the", "and", "of", "to", "in", "is", "that", "it", "was", "for", "with", "as"},
}


def detect_language(texts):
    sample = " ".join(texts)[:400_000]
    if arabic_ratio(sample) > 0.5:
        return "ar"
    words = Counter(lower_tr(w) for w in WORD_RE.findall(sample))
    scores = {lang: sum(words[w] for w in stop) for lang, stop in _STOP.items()}
    if len(_TURKISH_RE.findall(sample)) * 100 > len(sample):
        return "tr"
    return max(scores, key=scores.get) if any(scores.values()) else "tr"


# OCR'ın sık karıştırdığı harfler.
_CONFUSED = {
    "ı": "il1", "i": "ıl1", "l": "ıi1", "1": "ıil",
    "ş": "s", "s": "ş", "ğ": "g", "g": "ğ", "ö": "o", "o": "ö0", "0": "o",
    "ü": "u", "u": "ü", "ç": "c", "c": "çe", "e": "c",
}  # fmt: skip


def correct_word(word, vocab):
    """Düşük güvenli kelimeyi yalnızca tek bir belge içi aday varsa düzeltir."""
    low = lower_tr(word)
    if len(low) < 3 or vocab[low] >= 2:
        return word
    found = set()
    for i, char in enumerate(low):
        for other in _CONFUSED.get(char, ""):
            candidate = low[:i] + other + low[i + 1 :]
            if vocab[candidate] >= 2:
                found.add(candidate)
    if "rn" in low and vocab[low.replace("rn", "m", 1)] >= 2:
        found.add(low.replace("rn", "m", 1))
    if len(found) != 1:
        return word
    fixed = found.pop()
    if word[0].isupper():
        first = {"i": "İ", "ı": "I"}.get(fixed[0], fixed[0].upper())
        rest = fixed[1:]
        if word.isupper():
            rest = "".join({"i": "İ", "ı": "I"}.get(c, c.upper()) for c in rest)
        return first + rest
    return fixed
