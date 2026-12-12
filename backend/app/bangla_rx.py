"""Bangla medicine text for supplier matching: digits, units, forms, and a
sound key so "নাপা" can be compared with the listing "Napa".

The sound key only decides whether two spellings may be the same brand. A
listing still has to match strength and dosage form exactly, be the only such
match, and be confirmed by the user before it is used.
"""
import re

_DIGITS = str.maketrans("০১২৩৪৫৬৭৮৯", "0123456789")

# Longest first, so "মিলিগ্রাম" is not read as "মিলি" + "গ্রাম".
_UNITS = [
    ("মাইক্রোগ্রাম", "mcg"), ("এমসিজি", "mcg"), ("মিলিগ্রাম", "mg"),
    ("মি.গ্রা.", "mg"), ("মি.গ্রা", "mg"), ("মিগ্রা", "mg"), ("এমজি", "mg"),
    ("মিলিলিটার", "ml"), ("এমএল", "ml"), ("মিলি", "ml"), ("গ্রাম", "g"),
    ("আইইউ", "iu"),
]

FORMS = {
    "ট্যাবলেট": "tablet", "ট্যাব": "tablet",
    "ক্যাপসুল": "capsule", "ক্যাপ": "capsule", "সিরাপ": "syrup",
    "সাসপেনশন": "suspension", "ইনজেকশন": "injection", "ড্রপ": "drop",
    "ক্রিম": "cream", "মলম": "ointment", "জেল": "gel", "ইনহেলার": "inhaler",
}

_BANGLA = re.compile(r"[ঀ-৿]")


def has_bangla(text):
    return bool(_BANGLA.search(text or ""))


def ascii_units(text):
    """Bangla digits and unit words in English: "৫০০ মিগ্রা" -> "500 mg"."""
    text = (text or "").translate(_DIGITS)
    text = re.sub(r"(?<=\d),(?=\d{3}(?!\d))", "", text)  # 40,000 IU -> 40000 IU
    for word, unit in _UNITS:
        text = re.sub(r"(?<=\d)\s*" + re.escape(word), unit, text)
        text = re.sub(r"(?<![ঀ-৿])" + re.escape(word) + r"(?![ঀ-৿])", unit, text)
    return text


def form_text(form):
    form = re.sub("[‌‍]", "", (form or "")).strip()
    return FORMS.get(form, form)


def strength_key(strength):
    """One spelling per strength: no spaces, lower case, ingredients sorted,
    so "500 mg + 65 mg" and "65mg+500mg" are the same strength."""
    parts = re.sub(r"\s+", "", ascii_units(strength)).casefold().split("+")
    return "+".join(sorted(p for p in parts if p))


_CONSONANTS = {
    "ক": "k", "খ": "kh", "গ": "g", "ঘ": "gh", "ঙ": "ng", "চ": "ch", "ছ": "chh",
    "জ": "j", "ঝ": "jh", "ঞ": "n", "ট": "t", "ঠ": "th", "ড": "d", "ঢ": "dh",
    "ণ": "n", "ত": "t", "থ": "th", "দ": "d", "ধ": "dh", "ন": "n", "প": "p",
    "ফ": "f", "ব": "b", "ভ": "bh", "ম": "m", "য": "j", "র": "r", "ল": "l",
    "শ": "sh", "ষ": "sh", "স": "s", "হ": "h",
    "ড়": "r", "ঢ়": "rh", "য়": "y",
}
_VOWELS = {
    "অ": "o", "আ": "a", "ই": "i", "ঈ": "i", "উ": "u", "ঊ": "u", "ঋ": "ri",
    "এ": "e", "ঐ": "oi", "ও": "o", "ঔ": "ou",
}
_SIGNS = {
    "া": "a", "ি": "i", "ী": "i", "ু": "u", "ূ": "u", "ৃ": "ri", "ে": "e",
    "ৈ": "oi", "ো": "o", "ৌ": "ou",
}
_OTHER = {"ৎ": "t", "ং": "ng", "ঃ": "h", "ঁ": ""}
_HASANT = "্"


def transliterate(text):
    """Rough English spelling of a Bangla name, for searching: "সেকলো" -> "seklo".
    The inherent vowel is said only at the start of a word or after another
    bare consonant ("লসেকটিল" -> "losektil", "সারজেল" -> "sarjel")."""
    import unicodedata
    text = unicodedata.normalize("NFC", ascii_units(text))
    # NFC leaves য় ড় ঢ় as letter + nukta; use the single letters.
    for pair, single in (("য়", "য়"), ("ড়", "ড়"), ("ঢ়", "ঢ়")):
        text = text.replace(pair, single)
    # য-ফলা after a consonant ("ক্যা") is not said as a separate "j".
    text = re.sub("্য(?!়)", "", text)
    out = []
    prev_bare = False  # previous letter was a consonant with no vowel of its own
    word_start = True
    chars = list(text)
    for i, ch in enumerate(chars):
        nxt = chars[i + 1] if i + 1 < len(chars) else ""
        if ch in _CONSONANTS:
            out.append(_CONSONANTS[ch])
            if nxt in _SIGNS or nxt == _HASANT:
                prev_bare = False
            else:
                at_end = not nxt or not _BANGLA.match(nxt) or nxt in " -"
                if (word_start or prev_bare) and not at_end:
                    out.append("o")
                    prev_bare = False
                else:
                    prev_bare = not at_end
            word_start = False
        elif ch in _SIGNS:
            out.append(_SIGNS[ch])
        elif ch in _VOWELS:
            out.append(_VOWELS[ch])
            prev_bare = False
            word_start = False
        elif ch in _OTHER:
            out.append(_OTHER[ch])
        elif ch == _HASANT:
            pass
        else:
            out.append(ch)
            word_start = not ch.isalnum()
            prev_bare = False
    return re.sub(r"\s+", " ", "".join(out)).strip()


def _sounds(text):
    t = re.sub(r"[^a-z]", "", (text or "").casefold())
    t = t.replace("x", "ks").replace("ph", "f").replace("ck", "k").replace("q", "k")
    t = re.sub(r"c(?=[eiy])", "s", t).replace("c", "k")
    t = re.sub(r"g(?=[ei])", "j", t)
    t = t.replace("z", "j").replace("v", "b").replace("w", "o").replace("y", "i")
    t = re.sub(r"(?<=[^aeiou])h", "", t)  # kh, bh, th, sh -> k, b, t, s
    return re.sub(r"(.)\1+", r"\1", t)


def same_brand(bangla_name, listing_brand):
    """Whether a Bangla-script brand name may be this English listing brand.
    Vowels are compared loosely (Bangla writes Sergel as "সারজেল"), but the
    consonants must be the same and in order, and very short names must
    match exactly."""
    a, b = _sounds(transliterate(bangla_name)), _sounds(listing_brand)
    if not a or not b:
        return False
    loose = str.maketrans("aeiou", "aiiaa")
    if a.translate(loose) == b.translate(loose):
        return True
    skeleton = lambda s: re.sub(r"[aeiou]", "", s)
    starts_alike = (a[0] in "aeiou") == (b[0] in "aeiou")
    return len(skeleton(a)) >= 3 and skeleton(a) == skeleton(b) and starts_alike
