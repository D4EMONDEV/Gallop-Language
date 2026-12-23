# make            construit ./gallop
# make test       lance toutes les vérifications
# make compare    montre ce qui a changé depuis la version de bootstrap/
# make sanitize   relance les tests avec ASan et UBSan (compilateur et programmes)
# make bootstrap  adopte la version actuelle comme point de départ des prochaines constructions
# make install    installe dans $(PREFIX)/bin

CC      ?= cc
PREFIX  ?= $(HOME)/.local
SOURCES := $(filter-out compiler/runtime.gp,$(wildcard compiler/*.gp))
export GALLOP_CC ?= $(CC)

# Le compilateur est écrit en Gallop : il faut donc un compilateur Gallop pour le construire. C'est `build/seed`, fait à
# partir du C que le compilateur a produit pour lui-même.
gallop: build/seed $(SOURCES) compiler/runtime.gp
	build/seed build compiler/gallop.gp -o $@

build/seed: bootstrap/gallop.c
	mkdir -p build
	$(CC) -O0 -std=gnu17 -fwrapv -w $< -o $@ -lm

# Le runtime, que le compilateur recopie en tête de chaque programme.
compiler/runtime.gp: runtime/gallop_rt.h tools/embed.gp | build/seed
	build/seed run tools/embed.gp $< runtimeText > build/runtime.gp
	mv build/runtime.gp $@

test: self
	python3 tests/run.py ./gallop
	python3 tests/compiler.py ./gallop --avant build/seed

# Le compilateur se construit lui-même, et le résultat doit produire le même C que lui : il ne changera donc plus.
self: gallop
	mkdir -p build/self
	./gallop emit-c compiler/gallop.gp > build/self/gallop.c
	$(CC) -O0 -std=gnu17 -fwrapv -w build/self/gallop.c -o build/self/gallop -lm
	build/self/gallop emit-c compiler/gallop.gp | cmp - build/self/gallop.c

compare: gallop
	python3 tests/compiler.py ./gallop --avant build/seed --strict

bootstrap: test
	cmp -s build/self/gallop.c bootstrap/gallop.c || cp build/self/gallop.c bootstrap/gallop.c

SAN := -O1 -g -fsanitize=address,undefined -fno-sanitize-recover=all
sanitize: gallop
	mkdir -p build/san
	GALLOP_CFLAGS="$(SAN)" ./gallop build compiler/gallop.gp -o build/san/gallop
	python3 tests/run.py build/san/gallop --sanitize
	python3 tests/compiler.py ./gallop --sanitize

install: gallop
	install -Dm755 gallop "$(PREFIX)/bin/gallop"

clean:
	rm -rf build gallop

.PHONY: test self compare bootstrap sanitize install clean
