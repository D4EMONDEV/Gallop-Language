// Écrit en C ce qui ne sert qu'à « gallop test » : les appels de « check », et le main qui lance les tests.
import ast;
import c_display;
import c_output;
import c_writer;
import flow;
import source;
import type;
import typed;

class TestWriter {
    let writer: Writer;

    method emit(line: string) { writer.emit(line); }

    // check(condition). Si c'est une comparaison, ses deux valeurs sont gardées, pour les montrer en cas d'échec.
    method writeCheck(span: Span, condition: Value) {
        var sides: Value[] = [];
        var test = condition;
        if (condition.kind is Binary(op, left, right) && isComparison(op)) {
            let a = keep(dateOf(left) ?? left);
            let b = keep(dateOf(right) ?? right);
            sides = [a, b];
            let kind = ValueKind.Binary(op, sideWith(left, a), sideWith(right, b));
            test = newValue(condition.span, condition.type, kind);
        }
        emit("if (!${writer.writeCondition(test)}) {");
        writer.out.indent();
        let texts = if (areShown(sides)) sides.map(v => if (isNullLiteral(v)) "NULL" else writeSide(v)) else ["NULL", "NULL"];
        emit("gp_check_failed(${writer.where(span)}, ${quotedC(sourceOf(span, writer.here))}, ${texts.join(", ")});");
        writer.out.unindent();
        emit("}");
    }

    // Range cette valeur dans une variable C, pour ne la calculer qu'une fois.
    method(Value) keep(v: Value) {
        if (isNullLiteral(v)) { return v; }
        let known = Variable { name: "valeur", span: v.span, type: v.type, owner: null, isKnown: true };
        let text = writer.writeOwned(v);
        let name = writer.names.variable(known);
        emit("${writer.names.type(v.type)}${name} = ${text};");
        writer.own(v.type, name);
        return newValue(v.span, v.type, ValueKind.Local(known));
    }

    // Écrit cette valeur comme dans un programme : un texte garde ses guillemets.
    method(string) writeSide(v: Value) {
        let t = writer.newTemp();
        emit("gp_text ${t} = {0};");
        let display = DisplayWriter { writer: writer };
        display.open("{");
        display.emit("gp_text *b = &${t};");
        display.writeValue(v.type, writer.write(v, true).text);
        display.close("}");
        return "&${t}";
    }

    // Chaque test, précédé du fichier qui le contient si tous ne sont pas dans le fichier principal.
    method writeTable(tests: TypedMethod[], files: SourceFile[]) {
        let isSingle = tests.all(t => t.symbol.module.rank == 0);
        emit("static const gp_test tests[] = {");
        writer.out.indent();
        for (let t in tests) {
            let file = if (isSingle) "NULL" else quotedC(files[t.symbol.module.rank].path);
            emit("{${quotedC(t.symbol.decl.name.text)}, ${file}, ${writer.names.function(t.symbol)}},");
        }
        writer.out.unindent();
        emit("};");
    }
}

// Ce que le programme a écrit entre ces deux endroits, sur une seule ligne.
method(string) sourceOf(span: Span, file: SourceFile) {
    return file.text.substring(span.start, span.end()).split('\n').map(line => line.trim()).join(" ");
}

// Montre-t-on ces deux valeurs comparées ? « null », écrit dans la condition, n'apprend rien de plus.
method(bool) areShown(sides: Value[]) {
    return sides.length > 0 && sides.all(v => isNullLiteral(v) || obstacleIn(v.type, Use.Show, []) == null);
}

// Deux dates se comparent par le nombre que donne leur méthode « order » : c'est la date qu'il faut montrer. null si cette
// valeur n'est pas un tel nombre.
method(Value?) dateOf(v: Value) {
    return if (v.kind is Call(receiver, target, _) && target.isOrder()) receiver else null;
}

// Ce côté de la comparaison, calculé à partir de la valeur gardée.
method(Value) sideWith(v: Value, kept: Value) {
    return if (v.kind is Call(_, target, args) && target.isOrder()) newValue(v.span, v.type, ValueKind.Call(kept, target, args))
        else kept;
}
