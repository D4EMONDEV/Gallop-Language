// L'allure des pages, quand le site n'a ni modele.html ni style.css. Ces deux fichiers sont dans l'exécutable.

method(string) modeleDePage() { return readFile(inside("allure/modele.html"))!; }

method(string) feuilleDeStyle() { return readFile(inside("allure/style.css"))!; }
