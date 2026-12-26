// La même chose loin dans une longue chaîne, où ce qui disparaît est mis en attente.
class Maillon {
    let n: int;
    let gardés: Maillon[];
    var suivant: Maillon?;
    destructor() { //! destructeur_profond.gp:6 : un objet « Maillon » est encore utilisé après son destructeur
        { let moi = [this]; }
        if (n == 5) { gardés.push(this); }
        suivant = null;
    }
}
method main() {
    let gardés: Maillon[] = [];
    {
        var tête: Maillon? = null;
        for (var i = 0; i < 2000; i++) { tête = Maillon { n: i, gardés: gardés, suivant: tête }; }
    }
    println(gardés.length);
}
