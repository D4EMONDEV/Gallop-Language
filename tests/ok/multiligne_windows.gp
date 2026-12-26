method main() {
    let t = """
        un

        deux ${1 + 1}
        """;
    println(t.length);
    println(t == "un\n\ndeux 2");
    println(t.contains("\r"));
}
