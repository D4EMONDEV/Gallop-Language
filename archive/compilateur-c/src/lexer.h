// Analyse lexicale : texte source -> tableau de jetons.
#ifndef GALLOP_LEXER_H
#define GALLOP_LEXER_H

#include "common.h"

// Mots-clés utilisés par Gallop 0.1.
#define KEYWORDS(X)                                                            \
    X(METHOD, "method") X(CONSTRUCTOR, "constructor")                          \
    X(CLASS, "class") X(STRUCT, "struct") X(ENUM, "enum") X(MATCH, "match")    \
    X(LET, "let") X(VAR, "var") X(WEAK, "weak")                                \
    X(IMPORT, "import") X(PRIVATE, "private")                                 \
    X(IF, "if") X(ELSE, "else") X(WHILE, "while") X(FOR, "for") X(IN, "in")   \
    X(RETURN, "return") X(BREAK, "break") X(CONTINUE, "continue")              \
    X(TRUE, "true") X(FALSE, "false") X(NULL, "null") X(THIS, "this")          \
    X(KW_INT, "int") X(KW_FLOAT, "float") X(KW_DOUBLE, "double")               \
    X(KW_BOOL, "bool") X(KW_CHAR, "char") X(KW_STRING, "string")               \
    X(KW_VOID, "void")

// Mots-clés prévus par la spécification (section 9) mais pas encore définis.
#define RESERVED(X)                                                            \
    X("interface") X("exception") X("extends") X("implements")       \
    X("override") X("abstract") X("static") X("public")                        \
    X("protected") X("try") X("catch") X("finally") X("throw")

// Ponctuation, des symboles les plus longs aux plus courts.
#define PUNCTUATION(X)                                                         \
    X(EQ, "==") X(NE, "!=") X(LE, "<=") X(GE, ">=") X(ARROW, "=>")             \
    X(ANDAND, "&&") X(OROR, "||") X(PLUSPLUS, "++") X(MINUSMINUS, "--")        \
    X(PLUS_ASSIGN, "+=") X(MINUS_ASSIGN, "-=") X(STAR_ASSIGN, "*=")            \
    X(SLASH_ASSIGN, "/=") X(PERCENT_ASSIGN, "%=")                              \
    X(LPAREN, "(") X(RPAREN, ")") X(LBRACE, "{") X(RBRACE, "}")                \
    X(LBRACKET, "[") X(RBRACKET, "]")                                          \
    X(COMMA, ",") X(SEMICOLON, ";") X(COLON, ":") X(DOT, ".")                  \
    X(QUESTION, "?") X(ASSIGN, "=") X(LT, "<") X(GT, ">")                      \
    X(PLUS, "+") X(MINUS, "-") X(STAR, "*") X(SLASH, "/")                      \
    X(PERCENT, "%") X(BANG, "!")

typedef enum {
    TOK_EOF,
    TOK_IDENT,
    TOK_INT,
    TOK_FLOAT,
    TOK_CHAR, // 'a', code Unicode dans ival
    // Une chaîne "a${x}b" devient :
    // STR_BEGIN STR_TEXT(a) INTERP_BEGIN IDENT(x) INTERP_END STR_TEXT(b) STR_END
    TOK_STR_BEGIN,
    TOK_STR_TEXT,
    TOK_INTERP_BEGIN,
    TOK_INTERP_END,
    TOK_STR_END,
    TOK_RESERVED,
#define X(name, text) TOK_##name,
    KEYWORDS(X) PUNCTUATION(X)
#undef X
} TokenKind;

typedef struct {
    TokenKind kind;
    Span span;
    const char *text; // identificateur, ou texte de chaîne après échappements
    int text_len;
    uint64_t ival;
    double fval;
} Token;

typedef struct {
    Token *data;
    int len;
} TokenList;

TokenList lex(const Source *src);
const char *token_name(TokenKind kind); // pour les messages d'erreur

#endif
