// Point d'entrée du compilateur : ligne de commande et enchaînement des phases.
#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

#include "codegen.h"
#include "dump.h"
#include "lexer.h"
#include "modules.h"
#include "parser.h"
#include "sema.h"

static const char usage[] =
    "Gallop " GALLOP_VERSION "\n"
    "\n"
    "Usage :\n"
    "  gallop run fichier.gp [arguments]  compile et exécute ; les arguments vont à main(args)\n"
    "  gallop build fichier.gp [-o nom]   produit un exécutable natif\n"
    "  gallop check fichier.gp            vérifie sans compiler\n"
    "  gallop tokens fichier.gp           affiche le découpage en mots et symboles\n"
    "  gallop tree fichier.gp             affiche l'arbre syntaxique\n"
    "  gallop types fichier.gp            affiche le programme avec tous ses types\n"
    "  gallop emit-c fichier.gp           affiche le code C généré\n"
    "\n"
    "Options, à placer avant le fichier avec « run » :\n"
    "  -o NOM         nom de l'exécutable\n"
    "  --debug        sans optimisation, avec symboles pour gdb\n"
    "  --leak-check   signale en fin d'exécution les objets jamais libérés\n"
    "  --version      affiche la version\n"
    "\n"
    "Environnement :\n"
    "  GALLOP_CC      compilateur C à utiliser (cc par défaut)\n"
    "  GALLOP_CFLAGS  options supplémentaires pour ce compilateur\n";

// Lance une commande et attend sa fin. Renvoie le statut de waitpid.
static int spawn(char *const argv[]) {
    // Ctrl-C doit interrompre le programme lancé, pas le nettoyage qui suit.
    struct sigaction ignore = {.sa_handler = SIG_IGN}, old_int, old_quit;
    sigaction(SIGINT, &ignore, &old_int);
    sigaction(SIGQUIT, &ignore, &old_quit);
    pid_t pid = fork();
    if (pid == 0) {
        sigaction(SIGINT, &old_int, NULL);
        sigaction(SIGQUIT, &old_quit, NULL);
        execvp(argv[0], argv);
        fprintf(stderr, "gallop: impossible de lancer « %s »\n", argv[0]);
        _exit(127);
    }
    int status = -1;
    if (pid > 0)
        while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
    sigaction(SIGINT, &old_int, NULL);
    sigaction(SIGQUIT, &old_quit, NULL);
    return status;
}

static bool compile_c(const char *c_path, const char *exe, bool debug) {
    const char *cc = getenv("GALLOP_CC");
    const char *extra = getenv("GALLOP_CFLAGS");
    VEC(char *) args = {0};
    vec_push(&args, (char *)(cc && *cc ? cc : "cc"));
    vec_push(&args, "-std=gnu17");
    vec_push(&args, "-fwrapv");
    vec_push(&args, "-w");
    if (debug) {
        vec_push(&args, "-O0");
        vec_push(&args, "-g");
    } else {
        vec_push(&args, "-O2");
    }
    if (extra) {
        char *copy = arena_strndup(extra, strlen(extra));
        for (char *a = strtok(copy, " "); a; a = strtok(NULL, " ")) vec_push(&args, a);
    }
    vec_push(&args, (char *)c_path);
    vec_push(&args, "-o");
    vec_push(&args, (char *)exe);
    vec_push(&args, "-lm");
    vec_push(&args, NULL);
    int status = spawn(args.data);
    return WIFEXITED(status) && WEXITSTATUS(status) == 0;
}

static bool write_file(const char *path, const Buf *b) {
    FILE *f = fopen(path, "wb");
    if (!f) return false;
    bool ok = fwrite(b->data, 1, b->len, f) == b->len;
    return fclose(f) == 0 && ok;
}

// Nom par défaut de l'exécutable : « jeux/pong.gp » donne « pong ».
static const char *default_output(const char *path) {
    const char *slash = strrchr(path, '/');
    const char *base = slash ? slash + 1 : path;
    return arena_strndup(base, strlen(base) - 3);
}

typedef VEC(char *) Args;

// Pourquoi un programme s'est arrêté brusquement ; NULL si cela ne mérite pas de message, comme Ctrl-C.
static const char *stop_reason(int sig) {
    switch (sig) {
    case SIGILL: return "instruction inconnue du processeur";
    case SIGABRT: return "arrêt d'urgence";
    case SIGBUS: return "accès impossible à la mémoire";
    case SIGFPE: return "calcul impossible";
    case SIGKILL: return "arrêté par le système (mémoire insuffisante ?)";
    case SIGSEGV: return "accès interdit à la mémoire (récursion infinie ?)";
    case SIGTERM: return "arrêt demandé par un autre programme";
    default: return NULL;
    }
}

static int run_program(const char *exe, const Args *given) {
    Args args = {0};
    vec_push(&args, (char *)exe);
    for (int i = 0; i < given->len; i++) vec_push(&args, given->data[i]);
    vec_push(&args, NULL);
    int status = spawn(args.data);
    if (WIFEXITED(status)) return WEXITSTATUS(status);
    if (WIFSIGNALED(status)) {
        const char *reason = stop_reason(WTERMSIG(status));
        if (reason) fprintf(stderr, "gallop: programme interrompu : %s\n", reason);
        return 128 + WTERMSIG(status);
    }
    return 1;
}

int main(int argc, char **argv) {
    const char *command = NULL, *path = NULL, *output = NULL;
    CodegenOptions opts = {0};
    Args program_args = {0}; // ce qui suit le fichier dans « gallop run »
    for (int i = 1; i < argc; i++) {
        const char *a = argv[i];
        if (path && !strcmp(command, "run")) {
            vec_push(&program_args, argv[i]);
            continue;
        }
        if (!strcmp(a, "-h") || !strcmp(a, "--help") || !strcmp(a, "help")) {
            fputs(usage, stdout);
            return 0;
        }
        if (!strcmp(a, "--version")) {
            puts("Gallop " GALLOP_VERSION);
            return 0;
        }
        if (!strcmp(a, "--debug")) opts.debug = true;
        else if (!strcmp(a, "--leak-check")) opts.leak_check = true;
        else if (!strcmp(a, "-o")) {
            if (++i == argc) fatal("« -o » doit être suivi d'un nom");
            output = argv[i];
        } else if (a[0] == '-') fatal("option inconnue « %s » ; voir gallop --help", a);
        else if (!command) command = a;
        else if (!path) path = a;
        else fatal("argument en trop « %s »", a);
    }
    if (!command) {
        fputs(usage, stderr);
        return 2;
    }
    bool run = !strcmp(command, "run"), build = !strcmp(command, "build"),
         check = !strcmp(command, "check"), emit_c = !strcmp(command, "emit-c"), show_tokens = !strcmp(command, "tokens"),
         show_tree = !strcmp(command, "tree"), show_types = !strcmp(command, "types");
    if (!run && !build && !check && !emit_c && !show_tokens && !show_tree && !show_types)
        fatal("commande inconnue « %s » ; voir gallop --help", command);
    if (!path) fatal("fichier manquant : gallop %s fichier.gp", command);
    if (output && !build) fatal("« -o » ne s'utilise qu'avec « build »");
    size_t len = strlen(path);
    if (len < 4 || strcmp(path + len - 3, ".gp") || path[len - 4] == '/')
        fatal("« %s » n'est pas un fichier .gp", path);

    const char *problem;
    Source *src = source_load(path, &problem);
    if (!src) fatal("%s", problem);
    Program *prog = NULL;
    if (show_tokens) {
        print_tokens(src, lex(src));
    } else if (show_tree) { // ce fichier seul, sans ceux qu'il importe
        Program alone = {0};
        Module module = {.src = src};
        TokenList tokens = lex(src);
        if (!diag_error_count()) parse(tokens, &alone, &module);
        if (!diag_error_count()) print_tree(src, &alone, &module);
    } else {
        prog = load_program(src);
    }
    if (prog && !diag_error_count()) analyze(prog);
    if (show_types && !diag_error_count()) print_types(prog);
    if (prog && !diag_error_count() && !check && !show_types && !prog->main)
        fatal("%s : aucun point d'entrée ; ajoutez « method main() { ... } »", path);
    int errors = diag_error_count();
    if (errors) fprintf(stderr, "%d erreur%s\n", errors, errors > 1 ? "s" : "");
    if (errors || check || show_tokens || show_tree || show_types) {
        arena_free_all();
        return errors ? 1 : 0;
    }
    if (program_args.len && !prog->main->params.len)
        fatal("argument en trop « %s » : %s", program_args.data[0], program_args.data[0][0] == '-'
              ? "les options de gallop se placent avant le fichier"
              : "pour en recevoir, déclarez « method main(args: string[]) »");

    Buf c = {0};
    codegen(prog, opts, &c);
    int code = 0;
    if (emit_c) {
        fwrite(c.data, 1, c.len, stdout);
    } else {
        const char *tmp = getenv("TMPDIR");
        char *dir = arena_printf("%s/gallop-XXXXXX", tmp && *tmp ? tmp : "/tmp");
        if (!mkdtemp(dir)) fatal("impossible de créer un dossier temporaire ; vérifiez TMPDIR");
        const char *c_path = arena_printf("%s/programme.c", dir);
        const char *exe = run ? arena_printf("%s/programme", dir) : output ? output : default_output(path);
        if (!write_file(c_path, &c)) {
            fprintf(stderr, "gallop: impossible d'écrire « %s » (disque plein ?)\n", c_path);
            code = 1;
        } else if (!compile_c(c_path, exe, opts.debug)) {
            fprintf(stderr, "gallop: la compilation native a échoué\n");
            code = 1;
        } else if (run) {
            code = run_program(exe, &program_args);
        }
        unlink(c_path);
        if (run) unlink(exe);
        rmdir(dir);
    }
    buf_free(&c);
    arena_free_all();
    return code;
}
