// L'allure des pages, quand le site n'a ni modele.html ni style.css.

let PAGE = """
    <!doctype html>
    <html lang="{{langue}}" style="--couleur: {{couleur}}">
    <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>{{titre}}</title>
    <meta name="description" content="{{resume}}">
    <link rel="stylesheet" href="{{racine}}style.css">
    </head>
    <body>
    <header>
    <a class="site" href="{{accueil}}">{{site}}</a>
    <nav class="menu">
    {{menu}}
    </nav>
    </header>
    <div class="page">
    <main>
    {{date}}
    {{contenu}}
    </main>
    {{sommaire}}
    </div>
    </body>
    </html>

    """;

let FEUILLE = """
    :root {
        color-scheme: light dark;
        --fond: #fdfdfb; --encre: #20242c; --pale: #667080; --trait: #e3e5e8; --bloc: #f4f5f3;
        --lien: var(--couleur);
        --mot: #8a3ea8; --type: #1d6f8f; --texte: #2f7a3d; --nombre: #a8541a; --appel: #2a55a5;
    }
    @media (prefers-color-scheme: dark) {
        :root {
            --fond: #16181d; --encre: #dfe2e7; --pale: #98a1af; --trait: #2c3038; --bloc: #1e2127;
            --lien: color-mix(in oklab, var(--couleur) 55%, white);
            --mot: #cf9be6; --type: #7fc4de; --texte: #93cf9c; --nombre: #e6a673; --appel: #9dbcf5;
        }
    }
    * { box-sizing: border-box; }
    html { scroll-padding-top: 1.5rem; }
    body { margin: 0; background: var(--fond); color: var(--encre); font: 1.0625rem/1.65 system-ui, "Segoe UI", Ubuntu, sans-serif; overflow-wrap: break-word; }
    a { color: var(--lien); text-decoration-thickness: 1px; text-underline-offset: .18em; }
    a:hover { text-decoration-thickness: 2px; }
    a:focus-visible { outline: 2px solid var(--lien); outline-offset: 3px; border-radius: 2px; }

    header { display: flex; flex-wrap: wrap; align-items: baseline; gap: .4rem 2rem; max-width: 68rem; margin: 0 auto; padding: 1.6rem 1.5rem 1.2rem; }
    .site { font-size: 1.15rem; font-weight: 700; letter-spacing: -.01em; color: var(--encre); text-decoration: none; }
    .menu { display: flex; flex-wrap: wrap; gap: .2rem 1.4rem; }
    .menu a { color: var(--pale); text-decoration: none; padding: .15rem 0; border-bottom: 2px solid transparent; }
    .menu a:hover { color: var(--encre); }
    .menu a[aria-current] { color: var(--encre); border-color: var(--lien); }

    .page { display: flex; justify-content: space-between; gap: 3.5rem; max-width: 68rem; margin: 0 auto; padding: 1.5rem 1.5rem 6rem; }
    main { flex: 1 1 0; min-width: 0; max-width: 46rem; }
    .sommaire { flex: 0 0 15rem; position: sticky; top: 1.5rem; align-self: flex-start; max-height: calc(100vh - 3rem); overflow-y: auto; font-size: .9rem; line-height: 1.4; }
    .sommaire p { margin: .5rem 0; font-weight: 600; }
    .sommaire ul { list-style: none; margin: 0; padding: 0; border-left: 1px solid var(--trait); }
    .sommaire li { padding: .22rem 0 .22rem .9rem; }
    .sommaire a { color: var(--pale); text-decoration: none; }
    .sommaire a:hover { color: var(--lien); }
    @media (max-width: 60rem) { .sommaire { display: none; } }

    h1, h2, h3, h4 { line-height: 1.25; letter-spacing: -.015em; text-wrap: balance; }
    h1 { font-size: clamp(1.9rem, 1.4rem + 2.4vw, 2.7rem); margin: .2rem 0 1.4rem; }
    h2 { font-size: 1.55rem; margin: 3rem 0 .9rem; }
    h3 { font-size: 1.2rem; margin: 2.2rem 0 .6rem; }
    h4 { font-size: 1.05rem; margin: 1.6rem 0 .4rem; }
    .ancre { margin-left: .4em; color: var(--pale); text-decoration: none; opacity: 0; }
    :is(h1, h2, h3, h4):hover .ancre, .ancre:focus-visible { opacity: 1; }
    main > time { color: var(--pale); }
    p, ul, ol, blockquote, pre, .tableau { margin: 0 0 1.15rem; }
    ul, ol { padding-left: 1.5rem; }
    li { margin: .3rem 0; }
    li > :is(ul, ol, pre, p) { margin: .4rem 0; }
    li::marker { color: var(--pale); }
    img, video { max-width: 100%; height: auto; border-radius: 8px; }
    hr { border: 0; border-top: 1px solid var(--trait); margin: 2.5rem 0; }
    blockquote { margin-left: 0; padding: .1rem 0 .1rem 1.2rem; border-left: 3px solid var(--lien); color: var(--pale); }
    blockquote > :last-child { margin-bottom: 0; }

    code { font: .88em/1.5 ui-monospace, "Cascadia Code", "Ubuntu Mono", "DejaVu Sans Mono", monospace; background: var(--bloc); padding: .12em .35em; border-radius: 4px; }
    pre { background: var(--bloc); border: 1px solid var(--trait); border-radius: 8px; padding: .95rem 1.1rem; overflow-x: auto; font-size: .86rem; line-height: 1.55; }
    pre, .tableau, .sommaire { scrollbar-width: thin; scrollbar-color: var(--trait) transparent; }
    pre code { background: none; padding: 0; font-size: inherit; line-height: inherit; }
    .mot { color: var(--mot); } .type { color: var(--type); } .texte { color: var(--texte); } .nombre { color: var(--nombre); } .appel { color: var(--appel); }
    .note, .signe { color: var(--pale); } .tape { font-weight: 600; }

    .tableau { overflow-x: auto; }
    table { border-collapse: collapse; font-size: .95rem; font-variant-numeric: tabular-nums; }
    th, td { text-align: left; vertical-align: top; padding: .5rem 1.2rem .5rem 0; border-bottom: 1px solid var(--trait); }
    th { font-weight: 600; }
    td code { white-space: nowrap; } td + td code { white-space: normal; }
    .droite { text-align: right; } .centre { text-align: center; }

    .pages { list-style: none; padding: 0; }
    .pages li { margin: 0; padding: .9rem 0; border-top: 1px solid var(--trait); display: grid; grid-template-columns: 1fr auto; gap: 0 1.5rem; }
    .pages a { font-weight: 600; }
    .pages time { color: var(--pale); font-size: .92rem; }
    .pages p { grid-column: 1 / -1; margin: .2rem 0 0; color: var(--pale); }
    @media print { header nav, .sommaire, .ancre { display: none; } }

    """;
