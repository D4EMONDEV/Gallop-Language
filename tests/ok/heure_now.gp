// now() suffit, sans jamais nommer son type.
method main() {
    let t = now();
    println(t.hour >= 0 && t.hour < 24 && t.minute < 60 && t.second <= 60);
}
