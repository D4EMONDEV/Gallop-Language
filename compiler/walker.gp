// Passe par toutes les instructions et toutes les valeurs d'un programme vérifié. Qui y cherche quelque chose en hérite, et ne récrit que ce
// qui l'intéresse : voir risks.gp et doubts.gp.
import typed;

abstract class Walker {
    method visit(block: TypedBlock) { for (let s in block.statements) { visit(s); } }
    method visit(s: TypedStmt?) { if (s != null) { visit(s); } }
    method visit(v: Value?) { if (v != null) { visit(v); } }
    method visitAll(values: Value[]) { for (let v in values) { visit(v); } }

    method visit(s: TypedStmt) {
        match (s.kind) {
            Let(_, value) => visit(value);
            Assign(target, _, value) => { visit(target); visit(value); }
            Evaluate(value) => visit(value);
            Nested(block) => visit(block);
            If(condition, body, otherwise) => { visit(condition); visit(body); visit(otherwise); }
            While(condition, body) => { visit(condition); visit(body); }
            For(first, condition, step, body) => { visit(first); visit(condition); visit(step); visit(body); }
            ForEach(_, _, values, body) => { visit(values); visit(body); }
            ForRange(_, range, body) => { visit(range); visit(body); }
            Match(choice) => visit(choice);
            Return(value) => visit(value);
            Give(value) => visit(value);
            Super(_, args) => visitAll(args);
            Throw(value) => visit(value);
            Try(body, handlers, last) => {
                visit(body);
                for (let h in handlers) { visit(h.body); }
                if (last != null) { visit(last); }
            }
            Invalid, Break, Continue => {}
        }
    }

    method visit(range: TypedRange) { visit(range.first); visit(range.last); visit(range.step); }

    method visit(choice: TypedChoice) {
        visit(choice.value);
        for (let arm in choice.arms) { visit(arm.body); visit(arm.value); }
    }

    method visit(v: Value) {
        match (v.kind) {
            Field(base, _) => visit(base);
            Length(base) => visit(base);
            Access(_, value, result) => { visit(value); visit(result); }
            Call(receiver, _, args) => { visit(receiver); visitAll(args); }
            Builtin(receiver, _, args) => { visit(receiver); visitAll(args); }
            Random(range) => { if (range != null) { visit(range); } }
            Apply(callee, args) => { visit(callee); visitAll(args); }
            Insert(parts) => visitAll(parts);
            List(elements) => visitAll(elements);
            Repeat(value, count) => { visit(value); visit(count); }
            Map(keys, values) => { visitAll(keys); visitAll(values); }
            Index(base, index) => { visit(base); visit(index); }
            Object(_, fields) => { for (let g in fields) { visit(g.value); } }
            With(base, fields, _) => { visit(base); for (let g in fields) { visit(g.value); } }
            Let(_, value) => visit(value);
            Is(value, _) => visit(value);
            Case(_, args) => visitAll(args);
            Match(choice) => visit(choice);
            If(condition, values) => { visit(condition); visitAll(values); }
            Otherwise(_, value, values) => { visit(value); visitAll(values); }
            OrLeave(_, value, _, exit) => { visit(value); visit(exit); }
            Lambda(l) => visit(l);
            Unary(_, operand) => visit(operand);
            Binary(_, left, right) => { visit(left); visit(right); }
            Unwrap(operand) => visit(operand);
            Convert(value) => visit(value);
            Adapt(value) => visit(value);
            Invalid, Integer, Decimal, Boolean, Character, Text, Null, This, Super, Local, Constant, Static => {}
        }
    }

    method visit(l: Lambda) {
        visit(l.boundValue);
        visit(l.value);
        let block = l.statements;
        if (block != null) { visit(block); }
    }
}
