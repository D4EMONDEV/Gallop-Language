// Traduit ce qui ne sert qu'à « gallop test » : les appels de « check ». Ce qui lance les tests est dans m_program.gp et
// runtime/engine/tests.gp.
import ast;
import c_tests;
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
        w.homes[known] = Home { got: w.own(v.type, w.copied(w.writeOwned(v), v.type)) with { key: 0 } };
        return newValue(v.span, v.type, ValueKind.Local(known));
    }

    // Le texte de cette valeur, comme dans un programme : un texte garde ses guillemets.
    private method(int) textOf(v: Value) {
        let start = w.r.copyOf(w.r.load(w.gen.textTop()));
        TypeWriter { w: w }.addValue(v.type, w.write(v, true));
        return w.engine("endText", [start]);
    }
}
