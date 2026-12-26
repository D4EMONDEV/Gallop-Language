// Ce que Windows a de particulier au clavier. tests/fenetre.py --windows compare la sortie à touches.txt.
import pousse;

let BAS = 0x100; let HAUT = 0x101; let LETTRE = 0x102; let ALT_BAS = 0x104; let ALT_HAUT = 0x105;
let RELACHE = 0xC0000001;

method main(args: string[]) {
    let w = Window("Touches", 300, 200);
    let dis = (quoi: string) => {
        w.show();
        let bas: string[] = [];
        for (let k in [Key.A, Key.Control, Key.Alt, Key.Shift, Key.F10, Key.F4, Key.Digit7, Key.Left, Key.Delete]) { if (w.isDown(k)) { bas.push("${k}"); } }
        println("${quoi.alignLeft(20)} ${bas} [${w.typed}] ${w.wasPressed(Key.A)} ${w.wasTyped(Key.A)}");
    };
    dis("début");
    poste(0, BAS, 0x41, 0x1E0001);              // une touche ordinaire donne aussi son texte
    dis("a");
    poste(0, BAS, 0x41, 0x401E0001);            // et se répète
    dis("a, encore");
    poste(0, HAUT, 0x41, RELACHE | 0x1E0000);
    dis("relâché");
    poste(0, BAS, 0x11, 0x1D0001);              // AltGr : Windows ajoute un Ctrl devant
    poste(0, BAS, 0x12, 0x1380001);
    poste(0, LETTRE, 0x40, 1);
    dis("AltGr et @");
    poste(0, HAUT, 0x11, RELACHE | 0x1D0000);
    poste(0, HAUT, 0x12, RELACHE | 0x1380000);
    dis("relâché");
    poste(0, BAS, 0x11, 0x1D0001);
    dis("un vrai Ctrl");
    poste(0, HAUT, 0x11, RELACHE | 0x1D0000);
    poste(0, LETTRE, 0xD83D, 1);                // un émoji arrive en deux fois
    poste(0, LETTRE, 0xDC0E, 1);
    poste(0, LETTRE, 0xE9, 1);
    poste(0, LETTRE, 8, 1);                     // Retour arrière et Entrée ne sont pas du texte
    poste(0, LETTRE, 13, 1);
    dis("cheval");
    poste(0, ALT_BAS, 0x79, 0x440001);          // F10 et Alt ouvriraient un menu, et tout s'arrêterait
    dis("F10");
    poste(0, ALT_HAUT, 0x79, RELACHE | 0x440000);
    poste(0, ALT_BAS, 0x12, 0x20380001);
    poste(0, HAUT, 0x12, RELACHE | 0x380000);
    dis("Alt seul");
    poste(0, BAS, 0x67, 0x470001);              // le 7 du pavé numérique, puis une flèche
    poste(0, BAS, 0x25, 0x14B0001);
    dis("pavé et flèche");
    poste(0, BAS, 0x2E, 0x1530001);
    dis("Suppr");
    pousse_autre(0, 527);
    dis("ailleurs");
    println(w.isOpen());
    poste(0, ALT_BAS, 0x73, 0x203E0001);        // Alt+F4 la ferme
    w.show();
    w.show();
    println(w.isOpen());
}
