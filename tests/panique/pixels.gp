//! pixels.gp:4:5 Personne n'attrape cette erreur : MediaError { message: "setPixels veut un nombre par pixel, 6 pour 3 x 2, et en reçoit 5" }
method main() {
    let c = Canvas(3, 2);
    c.setPixels([1, 2, 3, 4, 5]);
}
