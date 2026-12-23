#include "modules.h"

#include <string.h>

#include "lexer.h"
#include "parser.h"

static const char *root;      // dossier du fichier principal, avec son « / » final ; vide si courant
static const char *root_name; // nom du fichier principal

static Module *add_module(Program *prog, Source *src, const char *file) {
    Module *m = NEW(Module);
    m->src = src;
    m->file = file;
    m->name = arena_strndup(file, strlen(file) - 3); // sans .gp
    for (char *c = (char *)m->name; *c; c++)
        if (*c == '/') *c = '.';
    vec_push(&prog->modules, m);
    return m;
}

// outils.texte -> outils/texte.gp
static const char *file_of(const char *name) {
    char *file = arena_printf("%s.gp", name);
    for (size_t i = 0; name[i]; i++)
        if (file[i] == '.') file[i] = '/';
    return file;
}

static bool exists(const char *file) { return file_exists(arena_printf("%s%s", root, file)); }

// Fin de message pour un fichier introuvable, quand on devine ce qui était voulu.
static const char *suggest_file(const Module *from, const char *name) {
    size_t len = strlen(name);
    if (len > 3 && !strcmp(name + len - 3, ".gp"))
        return arena_printf(" ; écrivez « import %.*s; », sans « .gp »", (int)len - 3, name);
    if (exists(arena_printf("../%s", file_of(name))))
        return arena_printf(" ; les imports partent du dossier de %s : donnez plutôt à gallop le fichier principal "
                            "du programme", root_name);
    const char *dot = strrchr(from->name, '.');
    if (!dot) return "";
    const char *near = arena_printf("%.*s.%s", (int)(dot - from->name), from->name, name);
    if (!exists(file_of(near))) return "";
    return arena_printf(" ; les imports partent du dossier de %s : écrivez « import %s; »", root_name, near);
}

static void load_import(Program *prog, Module *from, Import *import) {
    const char *file = file_of(import->name);
    if (!strcmp(file, from->file)) {
        diag_error(import->span, "un fichier ne s'importe pas lui-même");
        return;
    }
    for (Import *other = from->imports.data; other < import; other++)
        if (!strcmp(other->name, import->name)) {
            diag_warning(import->span, "« %s » est déjà importé", import->name);
            import->module = other->module;
            return;
        }
    for (int i = 0; i < prog->modules.len && !import->module; i++)
        if (!strcmp(prog->modules.data[i]->file, file)) import->module = prog->modules.data[i];
    if (import->module) return;
    const char *path = arena_printf("%s%s", root, file), *problem;
    Source *src = source_load(path, &problem);
    if (src) import->module = add_module(prog, src, file);
    else diag_error(import->span, "%s%s", problem, exists(file) ? "" : suggest_file(from, import->name));
}

Program *load_program(Source *main_file) {
    Program *prog = NEW(Program);
    const char *slash = strrchr(main_file->path, '/');
    root = arena_strndup(main_file->path, slash ? (size_t)(slash + 1 - main_file->path) : 0);
    root_name = slash ? slash + 1 : main_file->path;
    add_module(prog, main_file, root_name);
    for (int i = 0; i < prog->modules.len; i++) { // la liste s'allonge au fil des imports
        Module *m = prog->modules.data[i];
        int errors = diag_error_count();
        TokenList tokens = lex(m->src);
        if (diag_error_count() > errors) continue;
        parse(tokens, prog, m);
        for (int j = 0; j < m->imports.len; j++) load_import(prog, m, &m->imports.data[j]);
    }
    return prog;
}
