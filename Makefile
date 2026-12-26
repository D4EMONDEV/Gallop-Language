# make            construit ./gallop
# make test       lance toutes les vérifications
# make unit       lance seulement les tests du compilateur, en quelques secondes
# make machine    lance seulement les tests du code machine
# make compare    montre ce qui a changé depuis la version de bootstrap/
# make sanitize   relance les tests avec ASan et UBSan (compilateur et programmes)
# make bootstrap  adopte la version actuelle comme point de départ des prochaines constructions
# make install    installe dans $(PREFIX)/bin
# make install-vscode    installe l'extension de VS Code
# make installer  fabrique le fichier qui installe Gallop sur un autre ordinateur, dans dist/

CC      ?= cc
PREFIX  ?= $(HOME)/.local
EMBEDDED := compiler/runtime.gp compiler/library.gp compiler/network.gp compiler/network_c.gp \
            compiler/graphics.gp compiler/draw_c.gp compiler/window_c.gp compiler/tasks.gp compiler/task_c.gp \
            compiler/server.gp compiler/json_text.gp compiler/json_c.gp compiler/engine.gp
SOURCES := $(filter-out $(EMBEDDED) compiler/tests.gp compiler/m_random.gp,$(wildcard compiler/*.gp))
export GALLOP_CC ?= $(CC)

# Le compilateur est écrit en Gallop : il faut donc un compilateur Gallop pour le construire. C'est `build/seed`, fait à
# partir du C que le compilateur a produit pour lui-même.
gallop: build/seed $(SOURCES) $(EMBEDDED)
	build/seed build compiler/gallop.gp -o $@

build/seed: bootstrap/gallop.c
	mkdir -p build
	$(CC) -O0 -std=gnu17 -fwrapv -w $< -o $@ -lm

# Le runtime, que le compilateur recopie en tête de chaque programme.
compiler/runtime.gp: runtime/gallop_rt.h tools/embed.gp | build/seed
	build/seed run tools/embed.gp $< runtimeText > build/runtime.gp
	mv build/runtime.gp $@

# Ce que le langage fournit et qui s'écrit en Gallop.
compiler/library.gp: runtime/library.gp tools/embed.gp | build/seed
	build/seed run tools/embed.gp $< libraryText > build/library.gp
	mv build/library.gp $@

compiler/network.gp: runtime/network.gp tools/embed.gp | build/seed
	build/seed run tools/embed.gp $< networkText > build/network.gp
	mv build/network.gp $@

compiler/network_c.gp: runtime/gallop_net.h tools/embed.gp | build/seed
	build/seed run tools/embed.gp $< networkCode > build/network_c.gp
	mv build/network_c.gp $@

compiler/graphics.gp: runtime/graphics.gp tools/embed.gp | build/seed
	build/seed run tools/embed.gp $< graphicsText > build/graphics.gp
	mv build/graphics.gp $@

compiler/draw_c.gp: runtime/gallop_draw.h tools/embed.gp | build/seed
	build/seed run tools/embed.gp $< drawCode > build/draw_c.gp
	mv build/draw_c.gp $@

compiler/window_c.gp: runtime/gallop_win.h tools/embed.gp | build/seed
	build/seed run tools/embed.gp $< windowCode > build/window_c.gp
	mv build/window_c.gp $@

compiler/tasks.gp: runtime/tasks.gp tools/embed.gp | build/seed
	build/seed run tools/embed.gp $< tasksText > build/tasks.gp
	mv build/tasks.gp $@

compiler/task_c.gp: runtime/gallop_task.h tools/embed.gp | build/seed
	build/seed run tools/embed.gp $< taskCode > build/task_c.gp
	mv build/task_c.gp $@

compiler/server.gp: runtime/server.gp tools/embed.gp | build/seed
	build/seed run tools/embed.gp $< serverText > build/server.gp
	mv build/server.gp $@

compiler/json_text.gp: runtime/json.gp tools/embed.gp | build/seed
	build/seed run tools/embed.gp $< jsonText > build/json_text.gp
	mv build/json_text.gp $@

compiler/json_c.gp: runtime/gallop_json.h tools/embed.gp | build/seed
	build/seed run tools/embed.gp $< jsonCode > build/json_c.gp
	mv build/json_c.gp $@

# Le moteur des programmes en code machine : ses fichiers s'ajoutent l'un à l'autre, machine.gp d'abord.
ENGINE := runtime/engine/machine.gp $(filter-out runtime/engine/machine.gp,$(sort $(wildcard runtime/engine/*.gp)))
compiler/engine.gp: $(ENGINE) tools/embed.gp | build/seed
	cat $(ENGINE) > build/engine_all.gp
	build/seed run tools/embed.gp build/engine_all.gp engineText > build/engine.gp
	mv build/engine.gp $@

# Les vérifications écrites en Gallop se lancent avec la version précédente, build/seed : une faute de la nouvelle ne peut pas
# leur faire dire que tout va bien.
test: self unit machine
	build/seed run tests/run.gp ./gallop
	build/seed run tests/guide.gp ./gallop
	python3 tests/compiler.py ./gallop --avant build/seed
	python3 tests/editeur.py ./gallop
	python3 tests/reseau.py ./gallop
	python3 tests/fenetre.py ./gallop
	build/seed run tests/applications.gp ./gallop
	python3 tests/paquets.py ./gallop
	python3 tests/hasard_json.py ./gallop
	python3 tests/hasard_bibliotheques.py ./gallop 20

# Les blocs test "..." { } du compilateur. Sans --debug, le compilateur C mettrait longtemps à tout optimiser.
unit: gallop
	./gallop test --debug --leak-check compiler/tests.gp

# Le compilateur se construit lui-même, et le résultat doit produire le même C que lui : il ne changera donc plus.
self: gallop
	mkdir -p build/self
	./gallop emit-c compiler/gallop.gp > build/self/gallop.c
	$(CC) -O0 -std=gnu17 -fwrapv -w build/self/gallop.c -o build/self/gallop -lm
	build/self/gallop emit-c compiler/gallop.gp | cmp - build/self/gallop.c

# Le code machine, sans compilateur C : les mêmes programmes doivent donner les mêmes résultats, et le compilateur construit ainsi doit se
# reproduire à l'octet près, puis écrire le même C que l'autre.
machine: self
	build/seed run tests/run.gp ./gallop --native
	./gallop run tests/moving.gp ./gallop
	./gallop run compiler/m_random.gp 300
	./gallop test --native compiler/tests.gp
	python3 tests/hasard_json.py ./gallop --native 200
	python3 tests/hasard_bibliotheques.py ./gallop --native 100
	./gallop build --native compiler/gallop.gp -o build/self/native
	build/self/native build --native compiler/gallop.gp -o build/self/again
	cmp build/self/native build/self/again
	build/self/native emit-c compiler/gallop.gp | cmp - build/self/gallop.c

compare: gallop
	python3 tests/compiler.py ./gallop --avant build/seed --strict

bootstrap: test
	cmp -s build/self/gallop.c bootstrap/gallop.c || cp build/self/gallop.c bootstrap/gallop.c

SAN := -O1 -g -fsanitize=address,undefined -fno-sanitize-recover=all
sanitize: gallop
	mkdir -p build/san
	GALLOP_CFLAGS="$(SAN)" ./gallop build compiler/gallop.gp -o build/san/gallop
	GALLOP_CFLAGS="$(SAN)" ./gallop test --debug --leak-check compiler/tests.gp
	build/seed run tests/run.gp build/san/gallop --sanitize
	build/seed run tests/run.gp build/san/gallop --native
	build/seed build tests/guide.gp -o build/guide
	GALLOP_CFLAGS="$(SAN)" build/guide build/san/gallop
	python3 tests/compiler.py ./gallop --sanitize
	python3 tests/editeur.py ./gallop --sanitize
	python3 tests/reseau.py ./gallop --sanitize
	python3 tests/fenetre.py ./gallop --sanitize
	build/seed run tests/applications.gp ./gallop --sanitize
	python3 tests/paquets.py build/san/gallop --sanitize
	python3 tests/hasard_json.py build/san/gallop --sanitize
	GALLOP_CFLAGS="$(SAN)" python3 tests/hasard_bibliotheques.py build/san/gallop --leak-check 10

# Deux tâches ne doivent jamais toucher à la même mémoire en même temps.
threads: gallop
	build/seed run tests/run.gp ./gallop --threads

install: gallop
	install -Dm755 gallop "$(PREFIX)/bin/gallop"

install-vscode: gallop
	./gallop run tools/vsix.gp editors/vscode build/gallop.vsix
	code --install-extension build/gallop.vsix --force

# Un seul fichier, dans dist/, qui installe Gallop sur un autre ordinateur sans rien y compiler. Les deux programmes qu'il contient
# n'ont besoin d'aucune bibliothèque (-static) : ils se lancent sur n'importe quel Linux x86-64.
RELEASE := -std=gnu17 -fwrapv -w -O2 -flto=auto -static -s
installer: gallop
	mkdir -p build/installer
	./gallop emit-c compiler/gallop.gp > build/installer/gallop.c
	./gallop emit-c installer/setup.gp > build/installer/setup.c
	$(CC) $(RELEASE) build/installer/gallop.c -o build/installer/gallop -lm
	$(CC) $(RELEASE) build/installer/setup.c -o build/installer/setup -lm
	./gallop run tools/vsix.gp editors/vscode build/installer/gallop.vsix
	./gallop run installer/pack.gp build/installer dist

# L'installe dans des dossiers personnels vides, puis le retire.
test-installer: installer
	build/seed run tests/installer.gp dist/gallop-*-linux-x86_64.sh

clean:
	rm -rf build dist gallop

.PHONY: test unit self machine compare bootstrap sanitize threads install install-vscode installer test-installer clean
