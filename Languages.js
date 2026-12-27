.pragma library

const codes = ["en", "ru", "uk", "es", "de", "fr", "pt", "pl", "it", "ja", "ko", "zh-CN", "tr", "ar"]
const names = [
    "English", "Русский", "Українська", "Español", "Deutsch", "Français",
    "Português", "Polski", "Italiano", "日本語", "한국어", "中文", "Türkçe", "العربية"
]
const labels = names.map((name, i) => name + " (" + codes[i] + ")")

function indexOf(code) {
    const lower = code.toLowerCase();
    return codes.findIndex(c => c.toLowerCase() === lower);
}
