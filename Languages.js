.pragma library

const codes = ["en", "ru", "uk", "es", "de", "fr", "pt", "pl", "it", "ja", "ko", "zh-CN", "tr", "ar",
               "hy", "vi", "az", "zh-TW", "id", "nl", "fa", "hi", "bg", "hr", "sr", "bn"]
const names = [
    "English", "Русский", "Українська", "Español", "Deutsch", "Français",
    "Português", "Polski", "Italiano", "日本語", "한국어", "简体中文", "Türkçe", "العربية",
    "Հայերեն", "Tiếng Việt", "Azərbaycanca", "繁體中文", "Bahasa Indonesia", "Nederlands",
    "فارسی", "हिन्दी", "Български", "Hrvatski", "Српски", "বাংলা"
]
const labels = names.map((name, i) => name + " (" + codes[i] + ")")

function indexOf(code) {
    const lower = code.toLowerCase();
    return codes.findIndex(c => c.toLowerCase() === lower);
}
