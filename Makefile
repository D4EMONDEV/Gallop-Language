# make            construit ./gallop
# make test       lance toutes les vérifications ; make check-programs, check-pages... n'en lancent qu'une partie, comme le fait GitHub
# make unit       lance seulement les tests du compilateur, en quelques secondes
# make machine    lance seulement les tests du générateur de code machine
# make benchmarks mesure la vitesse de Gallop et de sept autres langages : voir benchmarks/
# make compare    montre ce qui a changé depuis la version de bootstrap/
# make bootstrap  adopte la version actuelle comme point de départ des prochaines constructions
# make install    installe dans $(PREFIX)/bin
# make install-vscode    installe l'extension de VS Code
# make site       fait le site de la documentation dans build/site ; GitHub le refait à chaque envoi
# make windows-command    fabrique build/windows/gallop.exe, la commande gallop pour Windows
# make windows-archive    met cette commande, l'extension, le guide et les exemples dans une archive, dans dist/
# make windows-installer  en fait un programme qui les installe, dans dist/ aussi
# make installer  fabrique le fichier qui installe Gallop sur un autre ordinateur, dans dist/

PREFIX  ?= $(HOME)/.local
# Le numéro de Gallop n'est écrit qu'une fois pour de bon, dans le compilateur ; make check-version dit où il reste à changer.
VERSION := $(shell sed -n 's/^private let VERSION = "Gallop \(.*\)";$$/\1/p' compiler/gallop.gp)
# Sur un ordinateur à processeur ARM64, c'est le Gallop déjà installé qui construit le nouveau : celui de bootstrap/ ne s'y lance pas.
ifeq ($(shell uname -m),aarch64)
SEED     := $(shell command -v gallop)
SEEDED   :=
MACHINE  := arm64
else
SEED     := bootstrap/gallop
SEEDED   := $(SEED)
MACHINE  := x86_64
endif
EMBEDDED := compiler/library.gp compiler/ranges.gp compiler/network.gp compiler/graphics.gp compiler/tasks.gp compiler/server.gp \
            compiler/json_text.gp compiler/secrets.gp compiler/engine.gp compiler/engine_linux.gp compiler/engine_linux_x64.gp compiler/engine_linux_arm64.gp \
            compiler/engine_windows.gp compiler/engine_network.gp \
            compiler/engine_network_linux.gp compiler/engine_network_windows.gp compiler/engine_graphics.gp \
            compiler/engine_graphics_linux.gp compiler/engine_graphics_windows.gp
SOURCES := $(filter-out $(EMBEDDED) compiler/tests.gp compiler/m_random.gp,$(wildcard compiler/*.gp))

# Le compilateur est écrit en Gallop : il faut donc un compilateur Gallop pour le construire. C'est celui de bootstrap/, une version
# précédente. Le résultat se construit ensuite lui-même : ./gallop ne doit ainsi plus rien à l'ancien générateur.
gallop: $(SEEDED) $(SOURCES) $(EMBEDDED)
	mkdir -p build
	$(SEED) build compiler/gallop.gp -o build/first
	build/first build compiler/gallop.gp -o $@

# Ce que le langage fournit et qui s'écrit en Gallop : le compilateur le contient, sous la forme d'un texte.
compiler/library.gp: runtime/library.gp tools/embed.gp
	mkdir -p build
	$(SEED) run tools/embed.gp $< libraryText > build/library.gp
	mv build/library.gp $@

compiler/ranges.gp: runtime/ranges.gp tools/embed.gp
	mkdir -p build
	$(SEED) run tools/embed.gp $< rangesText > build/ranges.gp
	mv build/ranges.gp $@

compiler/network.gp: runtime/network.gp tools/embed.gp
	mkdir -p build
	$(SEED) run tools/embed.gp $< networkText > build/network.gp
	mv build/network.gp $@

compiler/graphics.gp: runtime/graphics.gp tools/embed.gp
	mkdir -p build
	$(SEED) run tools/embed.gp $< graphicsText > build/graphics.gp
	mv build/graphics.gp $@

compiler/tasks.gp: runtime/tasks.gp tools/embed.gp
	mkdir -p build
	$(SEED) run tools/embed.gp $< tasksText > build/tasks.gp
	mv build/tasks.gp $@

compiler/server.gp: runtime/server.gp tools/embed.gp
	mkdir -p build
	$(SEED) run tools/embed.gp $< serverText > build/server.gp
	mv build/server.gp $@

compiler/secrets.gp: runtime/secrets.gp tools/embed.gp
	mkdir -p build
	$(SEED) run tools/embed.gp $< secretsText > build/secrets.gp
	mv build/secrets.gp $@

compiler/json_text.gp: runtime/json.gp tools/embed.gp
	mkdir -p build
	$(SEED) run tools/embed.gp $< jsonText > build/json_text.gp
	mv build/json_text.gp $@

# Le moteur : ses fichiers s'ajoutent l'un à l'autre, machine.gp d'abord. Le réseau et les dessins n'y sont que si le programme s'en sert, et chaque
# système a sa moitié ; pour Linux, chaque processeur y ajoute ses numéros. $(1) : le nom du morceau ; $(2) : son dossier ; $(3) : la méthode qui donnera son texte.
define ENGINE_PART
compiler/$(1).gp: $(sort $(wildcard $(2)/*.gp)) tools/embed.gp
	mkdir -p build
	cat $(filter %/machine.gp,$(wildcard $(2)/*.gp)) $(filter-out %/machine.gp,$(sort $(wildcard $(2)/*.gp))) > build/$(1)_all.gp
	$(SEED) run tools/embed.gp build/$(1)_all.gp $(3) > build/$(1).gp
	mv build/$(1).gp $$@
endef
$(eval $(call ENGINE_PART,engine,runtime/engine,engineText))
$(eval $(call ENGINE_PART,engine_linux,runtime/engine/linux,engineLinuxText))
$(eval $(call ENGINE_PART,engine_linux_x64,runtime/engine/linux/x64,engineLinuxX64Text))
$(eval $(call ENGINE_PART,engine_linux_arm64,runtime/engine/linux/arm64,engineLinuxArm64Text))
$(eval $(call ENGINE_PART,engine_windows,runtime/engine/windows,engineWindowsText))
$(eval $(call ENGINE_PART,engine_network,runtime/engine/network,engineNetworkText))
$(eval $(call ENGINE_PART,engine_network_linux,runtime/engine/network/linux,engineNetworkLinuxText))
$(eval $(call ENGINE_PART,engine_network_windows,runtime/engine/network/windows,engineNetworkWindowsText))
$(eval $(call ENGINE_PART,engine_graphics,runtime/engine/graphics,engineGraphicsText))
$(eval $(call ENGINE_PART,engine_graphics_linux,runtime/engine/graphics/linux,engineGraphicsLinuxText))
$(eval $(call ENGINE_PART,engine_graphics_windows,runtime/engine/graphics/windows,engineGraphicsWindowsText))

# Les vérifications écrites en Gallop se lancent avec la version de bootstrap/ : une faute de la nouvelle ne peut pas leur faire dire que
# tout va bien.
test: self unit machine check-programs check-pages check-compiler check-editor check-projects check-system

# Les programmes de tests/, avec et sans --debug.
check-programs: gallop
	$(SEED) run tests/run.gp ./gallop
	$(SEED) run tests/run.gp ./gallop --debug
	python3 tests/recursions.py ./gallop

# Le numéro du compilateur est aussi celui de l'extension, de l'installateur et des pages qui le citent.
NUMBERED := README.md docs/decisions.md docs/news.md installer/windows.txt installer/windows/gallop.toml editors/vscode/package.json
check-version:
	@for f in $(NUMBERED); do grep -qF "$(VERSION)" "$$f" || { echo "$$f ne parle pas de la version $(VERSION)"; exit 1; }; done
	@! grep -nE 'gallop-[0-9]+\.[0-9]+\.[0-9]+-|Installation de Gallop [0-9]' $(NUMBERED) | grep -vF "$(VERSION)"

# Les exemples de la documentation, et les listes de la bibliothèque standard.
check-pages: gallop check-version
	$(SEED) run tests/guide.gp ./gallop docs/news.md
	$(SEED) run tests/guide.gp ./gallop docs/strengths.md
	$(SEED) run tests/guide.gp ./gallop
	$(SEED) run tests/guide.gp ./gallop docs/library.md
	$(SEED) run tests/guide.gp ./gallop docs/decisions.md
	./gallop run compiler/library_page.gp

check-compiler: gallop
	python3 tests/compiler.py ./gallop --avant $(SEED)
	python3 tests/conseils.py ./gallop 400

check-editor: gallop
	python3 tests/editeur.py ./gallop

# Les programmes de applications/, puis des projets et leurs paquets.
check-projects: gallop
	$(SEED) run tests/applications.gp ./gallop
	python3 tests/paquets.py ./gallop
	python3 tests/registre.py ./gallop

# Les paquets du registre, tels qu'ils sont en ligne : « make test » s'en passe, car il ne sort pas de l'ordinateur.
check-libraries: gallop
	./gallop test tests/libraries.gp
	./gallop run tests/libraries.gp ./gallop

# Le réseau et les fenêtres.
check-system: gallop
	python3 tests/reseau.py ./gallop
	python3 tests/noms.py ./gallop 100
	python3 tests/fenetre.py ./gallop

# Les blocs test "..." { } du compilateur.
unit: gallop
	./gallop test --leak-check compiler/tests.gp

# Le compilateur se construit lui-même, et le résultat doit être le même que lui, à l'octet près.
self: gallop
	./gallop build compiler/gallop.gp -o build/again
	cmp gallop build/again

# Le générateur et le moteur, éprouvés par des programmes, des bibliothèques et des textes tirés au hasard ; puis les débogueurs.
machine: check-random check-debuggers

check-random: gallop
	./gallop run compiler/m_random.gp 300
	./gallop run compiler/m_random_counts.gp 40000
	./gallop run compiler/m_random_ranges.gp 60000
	./gallop run tests/moving.gp ./gallop
	python3 tests/ordre.py ./gallop 6
	python3 tests/hasard_json.py ./gallop 200
	python3 tests/hasard_bibliotheques.py ./gallop 100
	python3 tests/hasard_taches.py ./gallop 100
	python3 tests/hasard_octets.py ./gallop 100
	python3 tests/hasard_sauts.py ./gallop 100
	python3 tests/hasard_paires.py ./gallop 100
	python3 tests/hasard_tours.py ./gallop 100
	python3 tests/hasard_limites.py ./gallop 100
	python3 tests/hasard_comptes.py ./gallop 100
	python3 tests/hasard_constantes.py ./gallop 200
	python3 tests/hasard_programmes.py ./gallop 200
	python3 tests/hasard_sorties.py ./gallop 60
	python3 tests/hasard_match.py ./gallop 100
	python3 tests/hasard_fuites.py ./gallop 200

check-debuggers: gallop
	python3 tests/debogage.py ./gallop
	python3 tests/debogueur.py ./gallop

# Les programmes pour Windows, lancés par Wine ou par la commande $WINE. Les fenêtres demandent un écran où personne ne touche à rien, et le
# réseau, un fichier de certificats que l'on puisse compléter : voir le début de chaque essai. Il faut aussi x86_64-w64-mingw32-gcc et xdotool.
windows: gallop build/windows/gallop.exe build/windows/dll
	@set -- $${WINE:-wine}; command -v "$$1" > /dev/null || { echo "« make windows » demande Wine, qui lance les programmes de Windows"; exit 1; }
	python3 tests/windows.py ./gallop
	python3 tests/hasard_bibliotheques.py ./gallop --windows 60
	python3 tests/recursions.py ./gallop --windows
	python3 tests/debogueur.py build/windows/gallop.exe --windows
	python3 tests/reseau.py ./gallop --windows
	python3 tests/fenetre.py ./gallop --windows
	python3 tests/commande_windows.py ./gallop build/windows/gallop.exe
	$(MAKE) windows-installer
	WINEPREFIX="$(CURDIR)/build/essai-installateur" python3 tests/installateur_windows.py dist/gallop-$(VERSION)-windows-x86_64-setup.exe

# Chaque programme de tests/, fait pour x86-64 puis pour ARM64 et lancé par QEMU, doit faire la même chose : voir le début de l'essai.
arm64: gallop
	./gallop run compiler/m_random.gp 100 1 60 arm64
	python3 tests/arm64.py ./gallop
	python3 tests/arm64.py ./gallop --debug

# Tous les messages d'erreur dans une page à relire, build/messages.html.
messages: gallop
	python3 tests/messages.py ./gallop

# Compare les temps de dix programmes en huit langages : voir benchmarks/README.md. Cinq minutes environ, sans rien faire d'autre.
benchmarks: gallop
	GALLOP=./gallop ./gallop run benchmarks/run.gp

# Ce que répond ./gallop, pour vérifier gallop.exe sur un ordinateur où il ne marche pas.
build/windows/reponses.json: build/windows/gallop.exe
	python3 tests/commande_windows.py ./gallop --ecrire $@

site: gallop
	cd applications/site && ../../gallop run faire ../../docs ../../build/site

# La commande pour Windows : quelques fichiers de compiler/ y sont remplacés par ceux de compiler/windows/.
windows-command: build/windows/gallop.exe
build/windows/gallop.exe: gallop compiler/tests.gp $(wildcard compiler/windows/*.gp)
	rm -rf build/windows
	mkdir -p build/windows/compiler
	cp compiler/*.gp build/windows/compiler
	cp compiler/windows/*.gp build/windows/compiler
	cd build/windows && ../../gallop build --windows compiler/gallop.gp -o gallop.exe

# De même la commande pour les ordinateurs à processeur ARM64.
arm64-command: build/arm64/gallop
build/arm64/gallop: gallop
	mkdir -p build/arm64
	./gallop build --arm64 compiler/gallop.gp -o $@

compare: gallop
	python3 tests/compiler.py ./gallop --avant $(SEED) --strict

bootstrap: test
	cmp -s gallop $(SEED) || cp gallop $(SEED)

install: gallop
	install -Dm755 gallop "$(PREFIX)/bin/gallop"

install-vscode: gallop
	./gallop run tools/vsix.gp editors/vscode build/gallop.vsix
	code --install-extension build/gallop.vsix --force

# Un seul fichier, dans dist/, qui installe Gallop sur un autre ordinateur sans rien y compiler. Les deux programmes qu'il contient
# n'ont besoin que de la bibliothèque du C : ils se lancent sur n'importe quel Linux qui a ce processeur.
installer: gallop packages
	mkdir -p build/installer
	cp gallop build/installer/gallop
	./gallop --version > build/installer/version
	./gallop build installer/setup.gp -o build/installer/setup
	./gallop run tools/vsix.gp editors/vscode build/installer/gallop.vsix
	./gallop run installer/pack.gp build/installer dist $(MACHINE)

# De même pour ARM64, depuis un ordinateur qui a un autre processeur.
arm64-installer: build/arm64/gallop packages
	mkdir -p build/installer/arm64
	cp build/arm64/gallop build/installer/arm64/gallop
	./gallop --version > build/installer/arm64/version
	./gallop build --arm64 installer/setup.gp -o build/installer/arm64/setup
	./gallop run tools/vsix.gp editors/vscode build/installer/arm64/gallop.vsix
	./gallop run installer/pack.gp build/installer/arm64 dist arm64

# Ceux dont se servent les applications, que les installateurs emportent.
packages: gallop
	cd applications/budget && ../../gallop packages > /dev/null
	cd applications/photos && ../../gallop packages > /dev/null
	cd applications/maison && ../../gallop packages > /dev/null
	cd applications/echecs && ../../gallop packages > /dev/null
	cd applications/site && ../../gallop packages > /dev/null

# La commande pour Windows, l'extension, le guide et les exemples, dans une archive de dist/ à déballer où l'on veut. Les mêmes fichiers donnent
# toujours la même archive.
windows-archive: build/windows/gallop.exe
	rm -rf build/windows/gallop
	mkdir -p build/windows/gallop/docs dist
	cp build/windows/gallop.exe LICENSE build/windows/gallop
	cp installer/windows.txt build/windows/gallop/LISEZMOI.txt
	cp -r examples build/windows/gallop
	cp docs/*.md docs/*.png docs/*.jpg build/windows/gallop/docs
	./gallop run tools/vsix.gp editors/vscode build/windows/gallop/gallop.vsix
	find build/windows/gallop -exec touch -d 2026-01-01T00:00:00Z {} +
	rm -f dist/gallop-$(VERSION)-windows-x86_64.zip
	cd build/windows && find gallop | LC_ALL=C sort | TZ=UTC zip -Xq ../../dist/gallop-$(VERSION)-windows-x86_64.zip -@

# La même chose en un seul programme, à lancer d'un double-clic : il installe Gallop, le fait connaître des terminaux et sait le retirer.
windows-installer: windows-archive
	mkdir -p build/installer/windows
	cp installer/windows/*.gp installer/windows/gallop.* build/installer/windows
	cp dist/gallop-$(VERSION)-windows-x86_64.zip build/installer/windows/gallop.zip
	./gallop --version > build/installer/windows/version
	cd build && ../gallop build --windows installer/windows/uninstall.gp -o installer/windows/uninstall.exe
	cd build && ../gallop build --windows installer/windows/main.gp -o ../dist/gallop-$(VERSION)-windows-x86_64-setup.exe

# De quoi essayer tout Gallop sur un vrai PC sous Windows, sans y fabriquer quoi que ce soit : une archive à déplier, et un fichier à double-cliquer.
# Les fins de ligne d'un .cmd, et du texte que lit le Bloc-notes, sont celles de Windows.
WINDOWS_TESTS := build/essais-windows/gallop-essais
windows-tests: windows-installer build/windows/reponses.json build/windows/pousse.exe build/windows/a-la-main.exe build/windows/dll
	rm -rf build/essais-windows
	mkdir -p $(WINDOWS_TESTS)/sources/build dist
	git ls-files -z --cached --others --exclude-standard | grep -zvE '^(bootstrap|benchmarks|logo|archive)/|^docs/.*\.(png|jpg)$$' | xargs -0 cp --parents -t $(WINDOWS_TESTS)/sources
	cp -r build/windows $(WINDOWS_TESTS)/sources/build/windows
	rm -rf $(WINDOWS_TESTS)/sources/build/windows/gallop
	cp dist/gallop-$(VERSION)-windows-x86_64-setup.exe $(WINDOWS_TESTS)
	for f in essais.cmd LISEZMOI.txt; do sed 's/$$/\r/' tests/pc_windows/$$f > $(WINDOWS_TESTS)/$$f; done
	rm -f dist/gallop-$(VERSION)-windows-essais.zip
	cd build/essais-windows && zip -Xqr ../../dist/gallop-$(VERSION)-windows-essais.zip gallop-essais

# Le programme qui joue le rôle de l'utilisateur dans tests/fenetre.py, puis la fenêtre des questions.
build/windows/pousse.exe: build/windows/gallop.exe tests/fenetre/windows/pousse.c
	x86_64-w64-mingw32-gcc -O1 -static -o $@ tests/fenetre/windows/pousse.c -lws2_32 -lgdi32
build/windows/a-la-main.exe: build/windows/gallop.exe $(wildcard tests/pc_windows/*.gp)
	./gallop build --windows tests/pc_windows/main.gp -o $@

# Des bibliothèques tirées au hasard, et les programmes qui s'en servent : un vrai Windows n'a pas de compilateur C.
build/windows/dll: build/windows/gallop.exe tests/hasard_bibliotheques.py
	rm -rf build/windows/dll
	python3 tests/hasard_bibliotheques.py --fabriquer $@ 20 1

# L'installe dans des dossiers personnels vides, puis le retire.
test-installer: installer
	$(SEED) run tests/installer.gp dist/gallop-$(VERSION)-linux-$(MACHINE).sh

# Wine et QEMU, s'ils sont dans build/wine et build/arm, restent là : les refaire est long.
clean:
	rm -rf dist gallop
	if [ -d build ]; then find build -mindepth 1 -maxdepth 1 ! -name wine ! -name arm -exec rm -rf {} +; fi

.PHONY: test unit self machine check-programs check-version check-pages check-compiler check-editor check-projects check-system check-libraries check-random check-debuggers messages benchmarks windows windows-command windows-archive windows-installer site compare bootstrap install install-vscode installer arm64-command arm64-installer packages arm64 test-installer clean
