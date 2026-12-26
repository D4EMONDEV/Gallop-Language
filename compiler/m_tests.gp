// Traduit ce qui ne sert qu'à « gallop test » : les appels de « check ». Ce qui lance les tests est dans m_program.gp et
// runtime/engine/linux/tests.gp.
import ast;
import flow;
import m_ir;
import m_types;
import m_writer;
import source;
import type;
import typed;

class TestCode {
    let w: Writer;

    // check(condition). Si c'est une comparaison, ses deux valeurs sont gardées, pour les montrer en cas d'échec.
    method writeCheck(span: Span, condition: Value) {
        let r = w.r;
        var sides: Value[] = [];
        var test = condition;
        if (condition.kind is Binary(op, left, right) && isComparison(op)) {
            sides = [keep(dateOf(left) ?? left), keep(dateOf(right) ?? right)];
            test = newValue(condition.span, condition.type, ValueKind.Binary(op, sideWith(left, sides[0]), sideWith(right, sides[1])));
        }
        let fine = r.label();
        w.branchOn(test, fine, true);
        let texts = if (areShown(sides)) sides.map(v => if (isNullLiteral(v)) r.number(0) else textOf(v)) else [r.number(0), r.number(0)];
        w.run("failCheck", [w.where(span), w.literal(sourceOf(span, w.file)), texts[0], texts[1]]);
        r.stop();
        r.place(fine);
    }

    // Range cette valeur dans une variable, pour ne la calculer qu'une fois.
    private method(Value) keep(v: Value) {
        if (isNullLiteral(v)) { return v; }
        let known = Variable { name: "valeur", span: v.span, type: v.type, owner: null, isKnown: true };
        w.house(known, Home { got: w.own(v.type, w.copied(w.writeOwned(v), v.type)) with { key: 0 } });
        return newValue(v.span, v.type, ValueKind.Local(known));
    }

    // Le texte de cette valeur, comme dans un programme : un texte garde ses guillemets.
    private method(int) textOf(v: Value) {
        let start = w.r.copyOf(w.r.load(w.gen.textTop()));
        TypeWriter { w: w }.addValue(v.type, w.write(v, true));
        return w.engine("endText", [start]);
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
