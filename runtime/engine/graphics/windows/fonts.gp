// --- Les polices de Windows -----------------------------------------------------------------------------------

private let USUAL_FONTS = ["segoeui.ttf", "arial.ttf", "seguisym.ttf", "seguiemj.ttf", "msyh.ttc", "malgun.ttf", "YuGothM.ttc"];
private let NO_FONT = "aucune police trouvée pour écrire du texte";
private method(string[]) fontFolders() {
    return ["${getEnv("WINDIR") ?? "C:/Windows"}/Fonts", "${getEnv("LOCALAPPDATA") ?? ""}/Microsoft/Windows/Fonts"];
}
