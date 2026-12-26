exception Panne { message: string; method(string) toString() { return message; } }

method main() {
    throw Panne { message: "le disque est plein" }; //! Panne : le disque est plein
}
