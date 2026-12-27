// Trouve les int[] qui ne contiennent que des octets, comme ceux de readBytes, et les range sur un octet par nombre au lieu de huit.
//
// Un tableau se partage : tout ce qui peut désigner le même doit donc le voir rangé de la même façon. Les variables, les champs, les paramètres,
// les résultats et les expressions qui peuvent mener au même tableau forment un groupe. Un groupe garde des int ordinaires dès que l'un de ses
// tableaux sert à autre chose que ce qui est prévu ici, ou reçoit un nombre dont on ne sait pas qu'il va de 0 à 255. Le programme ne
// voit pas la différence, sauf en regardant la mémoire qu'il prend.
import ast;
import conversions;
import declarations;
import type;
import typed;

private class Group {
    var next: Group? = null;            // celui dans lequel il s'est fondu
    var isOrdinary: bool = false;
    var isUseful: bool = false;         // un fichier lu ou écrit, ou les octets d'un texte
    let values: Value[] = [];
    let items: Value[] = [];            // des éléments de ses tableaux, comme t[i]
    let rows: Value[] = [];             // des tableaux de taille fixe que l'on y ajoute, comme [0; 16]
    let variables: Variable[] = [];
    let fields: FieldSymbol[] = [];
    let methods: MethodSymbol[] = [];
    let followers: Group[] = [];        // ils contiennent des nombres pris dans celui-ci
}

class BytePacker {
    let typed: TypedProgram;
    let types: Types;
    private let groups: Group[] = [];
    private let variables: Group[Variable] = [];
    private let fields: Group[FieldSymbol] = [];
    private let results: Group[MethodSymbol] = [];
    private let bodies: TypedMethod[MethodSymbol] = [];
    private let declared: bool[Variable] = [];      // celles dont on a vu d'où vient la valeur
    private let bytes: Group[Variable] = [];        // des int qui sont des octets, si ce groupe est rangé serré
    private var current: Group? = null;             // ce que renvoie la méthode que l'on lit
    private var hasJson: bool = false;

    method run() {
        for (let t in typed.types) { for (let m in t.constructors + t.methods) { bodies[m.symbol] = m; } }
        for (let m in typed.methods + typed.tests) { bodies[m.symbol] = m; }
        for (let t in typed.types) {
            for (let f in t.symbol.fields) { if (let value = t.defaults[f.index]) { join(visit(value), groupOf(f)); } }
        }
        for (let _, m in bodies) { visit(m); }
        for (let x, g in variables) { if (declared[x] == null) { find(g).isOrdinary = true; } }
        if (hasJson) { for (let _, g in fields) { find(g).isOrdinary = true; } }
        spread();
        for (let g in groups) { if (g.next == null && !g.isOrdinary && g.isUseful) { pack(g); } }
    }

    // Un nombre pris dans un tableau ordinaire peut dépasser 255.
    private method spread() {
        let waiting = groups.filter(g => g.next == null && g.isOrdinary);
        while (waiting.length > 0) {
            for (let f in waiting.pop().followers) {
                let g = find(f);
                if (!g.isOrdinary) { g.isOrdinary = true; waiting.push(g); }
            }
        }
        for (let g in groups) { g.followers.clear(); }          // deux groupes peuvent se suivre l'un l'autre : ils ne disparaîtraient jamais
    }

    private method pack(g: Group) {
        let packed = (type: Type) => if (isNullable(type)) types.nullable(types.list(types.byteType)) else types.list(types.byteType);
        for (let v in g.values) { v.type = packed(v.type); }
        for (let v in g.items) { v.type = types.byteType; }
        for (let v in g.rows) { if (v.type.shape is Fixed(_, count)) { v.type = types.fixed(types.byteType, count); } }
        for (let x in g.variables) { x.type = packed(x.type); }
        for (let f in g.fields) { f.type = packed(f.type); }
        for (let m in g.methods) { m.result = packed(m.result); }
        for (let _, m in bodies) {
            for (let i, x in m.params) { if (g.variables.contains(x)) { m.symbol.params[i] = x.type; } }
        }
    }

    // --- Groupes ---

    private method(bool) isBytes(type: Type) { return underlying(type) == types.list(types.intType); }

    private method(Group) newGroup() {
        let g = Group { };
        groups.push(g);
        return g;
    }
    private method(Group) ordinary() {
        let g = newGroup();
        g.isOrdinary = true;
        return g;
    }
    private method(Group) useful() {
        let g = newGroup();
        g.isUseful = true;
        return g;
    }

    private method(Group) find(g: Group) {
        var at = g;
        while (let next = at.next) { at = next; }
        return at;
    }

    // Ces deux valeurs peuvent mener au même tableau. L'une est null si elle n'est pas un int[].
    private method(Group?) join(a: Group?, b: Group?) {
        if (a == null || b == null) { spoil(a); spoil(b); return a ?? b; }
        var big = find(a);
        var small = find(b);
        if (big == small) { return big; }
        if (big.values.length < small.values.length) { let kept = big; big = small; small = kept; }
        small.next = big;
        big.isOrdinary = big.isOrdinary || small.isOrdinary;
        big.isUseful = big.isUseful || small.isUseful;
        big.values.pushAll(small.values);
        big.items.pushAll(small.items);
        big.rows.pushAll(small.rows);
        big.variables.pushAll(small.variables);
        big.fields.pushAll(small.fields);
        big.methods.pushAll(small.methods);
        big.followers.pushAll(small.followers);
        return big;
    }
    private method spoil(g: Group?) { if (g != null) { find(g).isOrdinary = true; } }

    private method(Group?) groupOf(x: Variable) {
        if (!isBytes(x.type)) { return null; }
        if (let g = variables[x]) { return find(g); }
        let g = newGroup();
        g.variables.push(x);
        variables[x] = g;
        return g;
    }
    // La variable reçoit cette valeur.
    private method declare(x: Variable, value: Group?) {
        if (!isBytes(x.type)) { return; }
        declared[x] = true;
        join(groupOf(x), value);
    }

    private method(Group?) groupOf(f: FieldSymbol) {
        if (!isBytes(f.type)) { return null; }
        if (let g = fields[f]) { return find(g); }
        let g = newGroup();
        g.fields.push(f);
        fields[f] = g;
        // Les données d'un enum, et ce que partagent des bibliothèques en C, se lisent et s'écrivent autrement.
        let owner = f.owner;
        if (owner == null || owner.decl.header != null) { g.isOrdinary = true; }
        return g;
    }

    private method(Group?) resultOf(m: MethodSymbol) {
        if (!isBytes(m.result)) { return null; }
        if (let g = results[m]) { return find(g); }
        let g = newGroup();
        g.methods.push(m);
        results[m] = g;
        return g;
    }

    // Tous les appels de cette méthode sont-ils ceux que l'on voit ? Une autre classe peut en écrire une qui la remplace.
    private method(bool) isPlainMethod(m: MethodSymbol) {
        if (bodies[m] == null || m.decl.header != null) { return false; }
        let owner = m.owner ?? return true;
        return !owner.isInFamily() && !owner.isInterface() && owner.allInterfaces().length == 0;
    }

    // --- Méthodes et instructions ---

    private method visit(m: TypedMethod) {
        let isPlain = isPlainMethod(m.symbol);
        for (let x in m.params) { declare(x, if (isPlain) groupOf(x) else ordinary()); }
        current = resultOf(m.symbol);
        if (!isPlain) { spoil(current); }
        visit(m.body);
        current = null;
    }

    private method visit(block: TypedBlock) { for (let s in block.statements) { visit(s); } }
    private method visitStep(s: TypedStmt?) { if (s != null) { visit(s); } }

    private method visit(s: TypedStmt) {
        match (s.kind) {
            Let(x, value) => { if (value != null) { writeLet(x, value); } else { declare(x, groupOf(x)); } }
            Assign(target, op, value) => visitAssign(target, op, value);
            Evaluate(value) => visit(value);
            Nested(block) => visit(block);
            If(condition, body, otherwise) => { use(condition); visit(body); visitStep(otherwise); }
            While(condition, body) => { use(condition); visit(body); }
            For(first, condition, step, body) => {
                visitStep(first);
                if (condition != null) { use(condition); }
                visitStep(step);
                visit(body);
            }
            ForEach(x, second, values, body) => {
                let g = visit(values);
                if (g != null && !(second ?? x).isVar) { bytes[second ?? x] = g; }
                visit(body);
            }
            ForRange(_, range, body) => { visit(range); visit(body); }
            Match(choice) => visit(choice);
            Return(value) => { if (value != null) { join(visit(value), if (isBytes(value.type)) current ?? ordinary() else null); } }
            Give(value) => use(value);
            Super(_, args) => useAll(args);
            Throw(value) => use(value);
            Try(body, handlers, last) => {
                visit(body);
                for (let h in handlers) { visit(h.body); }
                if (last != null) { visit(last); }
            }
            Invalid, Break, Continue => {}
        }
    }

    private method writeLet(x: Variable, value: Value) {
        declare(x, visit(value));
        if (x.isVar || x.type != types.intType) { return; }
        let g = newGroup();
        if (isByte(value, g)) { bytes[x] = g; }
    }

    private method visitAssign(target: Value, op: Op?, value: Value) {
        let to = visit(target);
        let g = visit(value);
        if (target.kind is Index(base, _) && let list = known(base)) {      // t[i] = x
            if (op != null || !isByte(value, list)) { spoil(list); }
            return;
        }
        if (op == null || op == Op.Otherwise) { join(to, g); return; }
        spoil(to);
        spoil(g);
    }

    private method visit(range: TypedRange) {
        use(range.first);
        use(range.last);
        if (let step = range.step) { use(step); }
    }

    private method visit(choice: TypedChoice) {
        use(choice.value);
        for (let arm in choice.arms) {
            for (let p in arm.patterns) { if (p.kind is Value(value)) { use(value); } }
            visitStep(arm.body);
            if (let value = arm.value) { use(value); }
        }
    }

    // --- Valeurs ---

    // Rien n'est prévu pour ce que l'on fait de cette valeur.
    private method use(v: Value) { spoil(visit(v)); }
    private method useAll(values: Value[]) { for (let v in values) { use(v); } }

    // Le groupe de cette valeur, déjà visitée.
    private let seen: Group[Value] = [];
    private method(Group?) known(v: Value) {
        let g = seen[v];
        return if (g == null) null else find(g);
    }

    // Le groupe auquel appartient cette valeur ; null si ce n'est pas un int[].
    private method(Group?) visit(v: Value) {
        let found = read(v);
        if (!isBytes(v.type)) { spoil(found); return null; }
        let g = find(found ?? ordinary());
        g.values.push(v);
        seen[v] = g;
        return g;
    }

    private method(Group?) read(v: Value) {
        match (v.kind) {
            Null => return if (isBytes(v.type)) newGroup() else null;
            Local(x) => return groupOf(x);
            Field(base, f) => { use(base); return groupOf(f); }
            Length(base) => visit(base);
            Access(x, value, result) => { declare(x, visit(value)); return visit(result); }
            Call(receiver, target, args) => return visitCall(receiver, target, args);
            Builtin(receiver, name, args) => return visitBuiltin(v, receiver, name, args);
            Random(range) => { if (range != null) { visit(range); } }
            Apply(callee, args) => { use(callee); useAll(args); }
            Insert(parts) => { for (let p in parts) { visit(p); } }
            List(elements) => {
                useAll(elements);
                if (!isBytes(v.type)) { return null; }
                let g = newGroup();
                if (!elements.all(e => isByte(e, g))) { g.isOrdinary = true; }
                return g;
            }
            Repeat(value, count) => {
                use(value);
                use(count);
                if (!isBytes(v.type)) { return null; }
                let g = newGroup();
                if (!isByte(value, g)) { g.isOrdinary = true; }
                return g;
            }
            Map(keys, values) => { useAll(keys); useAll(values); }
            Index(base, index) => {
                let g = visit(base);
                use(index);
                if (g != null) { g.items.push(v); }
            }
            Object(_, given) => visitFields(given);
            With(base, given, _) => { use(base); visitFields(given); }
            Let(x, value) => declare(x, visit(value));
            Is(value, _) => use(value);
            Case(_, args) => useAll(args);
            Match(choice) => visit(choice);
            If(condition, values) => {
                use(condition);
                return join(visit(values[0]), visit(values[1]));
            }
            Otherwise(x, value, values) => {
                declare(x, visit(value));
                return join(visit(values[0]), visit(values[1]));
            }
            OrLeave(x, value, values, exit) => {
                declare(x, visit(value));
                visit(exit);
                return visit(values[0]);
            }
            Lambda(l) => visit(l);
            Unary(_, operand) => use(operand);
            Binary(op, left, right) => {
                let a = visit(left);
                let b = visit(right);
                if (isNull(left) || isNull(right)) { return null; }
                if (op == Op.Equal || op == Op.NotEqual) { join(a, b); } else { spoil(a); spoil(b); }
            }
            Unwrap(operand) => return visit(operand);
            Convert(value) => use(value);
            Adapt(value) => return visit(value);
            Invalid, Integer, Decimal, Boolean, Character, Text, This, Super, Constant, Static => {}
        }
        return null;
    }

    private method visitFields(given: GivenField[]) {
        for (let f in given) { join(visit(f.value), if (let field = f.field) groupOf(field) else null); }
    }

    // Une fonction rangée dans une valeur : ce qui l'appellera ne sait pas ce que l'on a choisi ici.
    private method visit(l: Lambda) {
        if (let bound = l.boundValue) { use(bound); }
        let outer = current;
        current = null;
        if (let value = l.value) { use(value); }
        if (let block = l.statements) { visit(block); }
        current = outer;
    }

    private method(Group?) visitCall(receiver: Value?, target: MethodSymbol, args: Value[]) {
        if (receiver != null) { use(receiver); }
        if (!isPlainMethod(target)) { useAll(args); return null; }
        let params = bodies[target]!.params;
        for (let i, a in args) { join(visit(a), groupOf(params[i])); }
        return if (target.decl.isConstructor) null else resultOf(target);
    }

    private method(Group?) visitBuiltin(v: Value, receiver: Value?, name: string, args: Value[]) {
        if (receiver == null) { return visitGlobal(v, name, args); }
        let g = visit(receiver);
        if (g == null) {
            useAll(args);
            return if (name == "toBytes" && isBytes(v.type)) useful() else null;
        }
        match (name) {
            "copy", "slice", "filter" => { useAll(args); return g; }
            "length", "last", "pick", "pop", "removeAt", "sum", "min", "max", "indexOf", "lastIndexOf", "contains", "reverse", "shuffle", "clear", "toText",
            "intAt", "littleIntAt", "doubleAt", "littleDoubleAt", "pushInt", "pushLittleInt", "pushDouble", "pushLittleDouble" => useAll(args);
            "find", "any", "all", "map" => {
                if (args[0].kind is Lambda(l) && l.variables.length == 1 && !l.variables[0].isVar) { bytes[l.variables[0]] = g; }
                useAll(args);
            }
            "push", "insert" => {
                useAll(args);
                if (!isByte(args.last(), g)) { spoil(g); }
            }
            "pushAll", "insertAll" => {
                useAll(args.slice(0, args.length - 1));
                let other = args.last();
                let more = visit(other);
                if (isByteRow(other, g)) { g.rows.push(other); } else { join(g, more); }
            }
            else => { spoil(g); useAll(args); }
        }
        return null;
    }

    // Un tableau de taille fixe écrit sur place, qui ne contient que des octets.
    private method(bool) isByteRow(v: Value, to: Group) {
        if (!(v.type.shape is Fixed(element, _) && element == types.intType)) { return false; }
        return match (v.kind) { Repeat(value, _) => isByte(value, to); List(elements) => elements.all(e => isByte(e, to)); else => false; };
    }

    private method(Group?) visitGlobal(v: Value, name: string, args: Value[]) {
        if (isPrintName(name)) { for (let a in args) { visit(a); } return null; }
        match (name) {
            "readBytes" => { useAll(args); return useful(); }
            "writeBytes", "appendBytes" => {
                use(args[0]);
                if (let g = visit(args[1])) { g.isUseful = true; }
            }
            "gp_read_json", "gp_write_json" => { hasJson = true; useAll(args); }
            JOIN => {
                if (!isBytes(v.type)) { useAll(args); return null; }
                let g = newGroup();
                for (let a in args) { join(g, visit(a)); }
                return find(g);
            }
            else => useAll(args);
        }
        return null;
    }

    // Ce nombre va-t-il toujours de 0 à 255 ? Peut-être seulement si un groupe est rangé serré : `to`, qui le reçoit, dépend alors de lui.
    private method(bool) isByte(v: Value, to: Group) {
        let follow = (g: Group?) => {
            if (g == null) { return false; }
            let from = find(g);
            if (from != find(to)) { from.followers.push(to); }
            return true;
        };
        return match (v.kind) {
            Integer(n) => n >= 0 && n <= 255;
            Constant(symbol) => symbol.value != null && isByte(symbol.value!, to);
            Local(x) => follow(bytes[x]);
            Index(base, _) => follow(known(base));
            Builtin(receiver, name, _) => receiver != null && (name == "last" || name == "pop" || name == "pick" || name == "removeAt") && follow(known(receiver));
            Binary(op, left, right) => op == Op.BitAnd && (isSmall(left) || isSmall(right));
            If(_, values) => values.all(x => isByte(x, to));
            else => false;
        };
    }
    private method(bool) isSmall(v: Value) {
        return match (v.kind) { Integer(n) => n >= 0 && n <= 255; Constant(symbol) => symbol.value != null && isSmall(symbol.value!); else => false; };
    }
}
