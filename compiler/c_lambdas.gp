// Traduit les fonctions x => ... en C.
//
// Chacune devient une fonction C et un objet gp_func qui garde les variables utilisées. Une variable qui ne change
// jamais y est copiée. Une « var » est partagée : elle vit alors dans une boîte, un petit objet du tas, et se lit comme
// un champ d'objet, car n'importe quel appel peut la modifier.
import c_copy;
import c_output;
import c_statements;
import c_writer;
import type;
import typed;

class Lambdas {
    let writer: Writer;

    method(Code) write(v: Value, l: Lambda) {
        let w = writer;
        let name = w.names.lambda(l);
        let isKeeping = l.captures.length > 0 || l.usesThis;
        writeFunction(v, l, name, isKeeping);
        if (!isKeeping) { // rien à garder : un seul objet suffit
            w.lambdaTypes.write("static gp_func ${name}_value = {{GP_IMMORTAL, GP_WEAK, &${name}_type}, "
                + "(void (*)(void))${name}_code};");
            return Code { text: "(&${name}_value)" };
        }
        let boundValue = l.boundValue;
        let bound = if (boundValue != null) w.writeOwned(boundValue) else "";
        let f = w.newTemp();
        let t = w.newTemp();
        w.emit("${name} *${f} = gp_alloc(sizeof(${name}), &${name}_type);");
        w.emit("${f}->base.code = (void (*)(void))${name}_code;");
        if (l.usesThis) {
            w.become();
            w.retain(w.self!, "self");
            w.emit("${f}->self = self;");
        }
        for (let c in l.captures) {
            let field = w.names.variable(c);
            let isBound = c == l.bound;
            let value = if (isBound) bound else field;
            if (c.isShared) { w.emit("gp_retain(${value});"); }
            else if (!isBound) { w.retain(c.type, value); }
            w.emit("${f}->${field} = ${value};");
        }
        w.emit("gp_func *${t} = &${f}->base;");
        return w.own(v.type, t);
    }

    method(string) params(l: Lambda) {
        return "gp_func *env" + l.variables.map(x => ", ${declared(x)}").join("");
    }

    method(string) declared(x: Variable) { return writer.names.type(x.type) + writer.names.variable(x); }

    // Une variable telle que la garde une fonction x => ...
    method(string) captured(x: Variable) {
        let type = if (x.isShared) "gp_box_${x.number} *" else writer.names.type(x.type);
        return type + writer.names.variable(x);
    }

    // Écrit la fonction C et la description de l'objet qui la représente.
    method writeFunction(v: Value, l: Lambda, name: string, isKeeping: bool) {
        let w = writer;
        let result = elementOf(v.type);
        let out = w.out;
        let temps = w.temps;
        let locals = w.locals;
        let inConstructor = w.inConstructor;
        let isPart = w.isPart;
        let scope = w.scope;
        let buffers = w.buffers;
        let caught = w.caught;
        let outerResult = w.result;
        w.temps = [];
        w.locals = [];
        w.inConstructor = false;
        w.isPart = false;
        w.scope = null;
        w.buffers = [];
        w.caught = [];
        w.result = if (isVoid(result)) null else result;

        w.out = w.lambdaTypes;
        if (isKeeping) { writeKept(l, name); }
        let label = quotedC("fonction (${w.here.path}:${w.lineOf(v.span)})");
        let ending = if (isKeeping) CopyWriter { writer: w }.describe(name, "${name}_remap") else "";
        w.emit("static gp_type ${name}_type = {${label}, ${if (isKeeping) "${name}_drop" else "NULL"}, 0${ending}};");
        let header = "static ${w.names.type(result)}${name}_code(${params(l)})";
        w.emit("${header};");
        w.infos.push(name);

        let code = Output { };
        w.out = code;
        w.emit("${header} {");
        code.indent();
        // Les variables gardées sont empruntées à la fonction, que l'appelant garde en vie.
        if (l.usesThis) { w.emit("${w.names.type(w.self!)}self = ((${name} *)env)->self;"); }
        for (let c in l.captures) { w.emit("${captured(c)} = ((${name} *)env)->${w.names.variable(c)};"); }
        let block = l.statements;
        if (block != null) {
            code.unindent();
            StatementWriter { writer: w }.writeBlock(block);
        } else {
            writeBody(l.value!, result);
            code.unindent();
        }
        w.emit("}\n");
        w.lambdaBodies.write(code.lines.join("\n"));

        w.out = out;
        w.temps = temps;
        w.locals = locals;
        w.inConstructor = inConstructor;
        w.isPart = isPart;
        w.scope = scope;
        w.buffers = buffers;
        w.caught = caught;
        w.result = outerResult;
    }

    method writeBody(body: Value, result: Type) {
        let w = writer;
        if (isVoid(result)) {
            w.write(body, true);
            w.releaseTemps(0);
            return;
        }
        var text = w.writeOwned(body);
        if (w.temps.length > 0) {
            let t = w.newTemp();
            w.emit("${w.names.type(result)}${t} = ${text};");
            text = t;
        }
        w.releaseTemps(0);
        w.emit("return ${text};");
    }

    // La struct qui garde les variables, et la fonction qui les relâche.
    method writeKept(l: Lambda, name: string) {
        let w = writer;
        w.emit("typedef struct {");
        w.out.indent();
        w.emit("gp_func base;");
        if (l.usesThis) { w.emit("${w.names.type(w.self!)}self;"); }
        for (let c in l.captures) { w.emit("${captured(c)};"); }
        w.out.unindent();
        w.emit("} ${name};");
        w.emit("static void ${name}_drop(void *object) {");
        w.out.indent();
        w.emit("${name} *f = object;");
        let kept = l.captures.copy();
        kept.sortBy(c => -c.number); // la dernière déclarée d'abord, comme à la fin d'un bloc
        for (let c in kept) {
            let field = "f->${w.names.variable(c)}";
            if (c.isShared) { w.emit("gp_release(${field});"); } else { w.release(c.type, field); }
        }
        if (l.usesThis) { w.release(w.self!, "f->self"); }
        w.out.unindent();
        w.emit("}");
        if (!w.hasTasks) { return; }
        let copies = CopyWriter { writer: w };
        copies.open("static void ${name}_remap(gp_copier *c, void *object)");
        w.emit("${name} *f = object;");
        if (l.usesThis) { copies.remap(w.self!, "f->self", false); }
        for (let c in l.captures) {
            let field = "f->${w.names.variable(c)}";
            if (c.isShared) { w.emit("${field} = gp_copy_object(c, ${field});"); } else { copies.remap(c.type, field, false); }
        }
        copies.close();
    }

    // La boîte où vit une variable partagée.
    method declareBox(x: Variable) {
        let w = writer;
        let out = w.out;
        w.out = w.lambdaTypes;
        let name = "gp_box_${x.number}";
        let isCounted = x.isWeak || hasRefs(x.type);
        w.emit("typedef struct { gp_obj head; ${w.names.type(x.type)}value; } ${name};");
        if (isCounted) {
            w.emit("static void ${name}_drop(void *object) {");
            w.out.indent();
            w.release(x.type, "((${name} *)object)->value", x.isWeak);
            w.out.unindent();
            w.emit("}");
        }
        let copies = CopyWriter { writer: w };
        if (w.hasTasks) {
            copies.open("static void ${name}_remap(gp_copier *c, void *object)");
            copies.remap(x.type, "((${name} *)object)->value", x.isWeak);
            copies.close();
        }
        w.emit("static gp_type ${name}_type = {${quotedC("variable ${x.name}")}, "
            + "${if (isCounted) "${name}_drop" else "NULL"}, 0${copies.describe(name, "${name}_remap")}};");
        w.infos.push(name);
        w.out = out;
    }
}
