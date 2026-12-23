# Le premier compilateur Gallop, écrit en C, tel qu'il était quand la version en Gallop l'a remplacé.
# make   construit ./gallop dans ce dossier

CC      ?= cc
CFLAGS  ?= -O2 -g
WARN    := -std=c17 -D_GNU_SOURCE -Wall -Wextra -Wshadow -Wstrict-prototypes
OBJS    := $(patsubst src/%.c,build/%.o,$(wildcard src/*.c))

gallop: $(OBJS)
	$(CC) $(CFLAGS) $^ -o $@ -lm

build/%.o: src/%.c build/runtime_embed.h $(wildcard src/*.h)
	$(CC) $(WARN) $(CFLAGS) -Ibuild -c $< -o $@

build/runtime_embed.h: runtime/gallop_rt.h tools/embed.c
	mkdir -p build
	$(CC) $(WARN) tools/embed.c -o build/embed
	build/embed $< gallop_runtime > $@

clean:
	rm -rf build gallop

.PHONY: clean
