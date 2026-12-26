// --- Les polices de Linux -------------------------------------------------------------------------------------

private let USUAL_FONTS = ["DejaVuSans.ttf", "NotoSans-Regular.ttf", "LiberationSans-Regular.ttf", "Arial.ttf", "NotoSansSymbols2-Regular.ttf",
    "NotoSansSymbols-Regular.ttf"];

private let NO_FONT = "aucune police trouvée pour écrire du texte (sudo apt install fonts-dejavu-core)";
private method(string[]) fontFolders() { return ["/usr/share/fonts", "/usr/local/share/fonts", (getEnv("HOME") ?? "") + "/.local/share/fonts"]; }
