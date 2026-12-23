method f(d: int[string]) {}
method f(d: int[char]) {}

method suite(t: int[string]?) {
    println(t["a"]!); //! peut être null
    println(t.length); //! peut être null
    for (let k in t) {} //! pas une valeur de type « int[string]? »
    if (["a": 1] == ["a": 1]) {} //! ne s'applique pas
    f([]); //! ambigu
    println(["a": 1].length["b"]); //! pas à « int »
}

method main() {}
