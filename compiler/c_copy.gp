// Écrit les fonctions C qui recopient une valeur pour une autre tâche. Seul un programme qui lance des tâches en a besoin.
//
// Le runtime recopie d'abord l'objet tel quel : voir gp_copy_object. Ses références mènent alors encore aux originaux, et la
// fonction « remap » de son type les remplace par des références vers leurs copies.
import c_names;
import c_writer;
import type;
import typed;

class CopyWriter {
    let writer: Writer;

    method emit(line: string) { writer.emit(line); }

    // La fin d'un gp_type : la taille de l'objet, et sa fonction s'il en a une.
    method(string) describe(size: string, remap: string?) {
        if (!writer.hasTasks) { return ""; }
        return ", .size = sizeof(${size})${if (remap != null) ", .remap = " + remap else ""}";
    }

    // Remplace les références de la valeur rangée ici par des références vers leurs copies.
    method remap(type: Type, place: string, isWeak: bool) {
        if (isWeak) { emit("gp_copy_weak(c, &${place});"); return; }
        if (!needsCopy(type)) { return; }
        match (type.shape) {
            Struct, Fixed => emit("${writer.names.composite(type)}_remap(c, &${place});");
            Foreign => {
                let symbol = type.symbol!;
                emit(if (symbol.module.isLibrary) "if (${place}) ${place} = gp_share_${symbol.name()}(${place});"
                    else "${place} = gp_copy_nothing(c, ${place});");
            }
            Nullable(base) => {
                if (!isValueOptional(type)) { remap(base, place, false); return; }
                emit("if (${place}.has) {");
                remap(base, place + ".value", false);
                emit("}");
            }
            else => emit("${place} = gp_copy_object(c, ${place});");
        }
    }

    method remap(f: FieldSymbol, place: string) { remap(f.type, place, f.isWeak()); }

    // Celle d'une struct ou d'un T[3], qui sont rangés dans un autre objet.
    method writeInner(type: Type) {
        if (!writer.hasTasks || !needsCopy(type)) { return; }
        let name = writer.names.composite(type);
        open("static void ${name}_remap(gp_copier *c, ${name} *v)");
        let size = sizeOf(type);
        if (size != null) {
            emit("for (int64_t i = 0; i < ${size}; i++) {");
            remap(elementOf(type), "v->v[i]", false);
            emit("}");
        } else {
            for (let f in type.symbol!.fields) { remap(f, "v->${writer.names.field(f)}"); }
        }
        close();
    }

    // Celle d'une classe, ou d'un enum qui transporte des données. `lost` : le gp_type d'une copie à laquelle il manque une adresse du
    // C, et que son destructeur ne doit donc pas toucher.
    method(string?) writeObject(s: TypeSymbol, lost: string?) {
        let parts = s.fields + s.cases.map(c => c.fields).flatten();
        if (!writer.hasTasks || !parts.any(f => f.isWeak() || needsCopy(f.type))) { return null; }
        let names = writer.names;
        let name = names.symbol(s);
        open("static void ${name}_remap(gp_copier *c, void *object)");
        emit("${name} *self = object;");
        if (lost != null) { emit("c->is_lost = false;"); }
        for (let f in s.fields) { remap(f, "${writer.view("self", s, f.owner ?? s)}->${names.field(f)}"); }
        if (s.isEnum()) {
            emit("switch (self->tag) {");
            for (let c in s.cases) {
                emit("case ${c.index}:");
                for (let f in c.fields) { remap(f, "self->u.c${c.index}.${names.field(f)}"); }
                emit("break;");
            }
            emit("}");
        }
        if (lost != null) { emit("if (c->is_lost) gp_become(self, &${lost});"); }
        close();
        return "${name}_remap";
    }

    // Celles d'un tableau ou d'un dictionnaire, dont le contenu est rangé à part. Renvoie la fin de leur gp_type.
    method(string) writeGrowing(type: Type) {
        if (!writer.hasTasks) { return ""; }
        let names = writer.names;
        let name = names.composite(type);
        let element = elementOf(type);
        let size = "sizeof(${names.type(element).trim()})";
        open("static void ${name}_remap(gp_copier *c, void *object)");
        if (isMap(type)) {
            emit("gp_map *m = object;");
            emit("gp_map_detach(m, ${size});");
            let isMoved = isKeyedByObject(keyOf(type));     // les copies ont une autre adresse
            if (needsCopy(keyOf(type)) || needsCopy(element)) {
                emit("for (int64_t i = 0; i < m->used; i++) {");
                emit("if (!m->hashes[i]) continue;");
                let key = writer.keyAt(type, "m", "i");
                remap(keyOf(type), key, false);
                if (isMoved) { emit("m->hashes[i] = gp_hash_end(${names.hash(keyOf(type), key)});"); }
                remap(element, writer.valueAt(type, "m", "i"), false);
                emit("}");
                if (isMoved) { emit("gp_map_resize(m, m->cap, ${size});"); }     // refait son index
            }
        } else {
            emit("gp_array *a = object;");
            emit("gp_array_detach(a, ${size});");
            if (needsCopy(element)) {
                emit("for (int64_t i = 0; i < a->len; i++) {");
                remap(element, "((${names.type(element)}*)a->data)[i]", false);
                emit("}");
            }
        }
        close();
        return if (isMap(type)) describe("gp_map", "${name}_remap") else "${describe("gp_array", "${name}_remap")}, .item = ${size}"
            + (if (needsCopy(element)) ", .is_deep = true" else "");
    }

    // Les champs « static var » : chaque tâche a les siens, qui partent d'une copie de ceux de la tâche qui la lance.
    method writeStatics(statics: ConstantSymbol[]) {
        let names = writer.names;
        if (statics.length > 0) {
            emit("typedef struct {");
            for (let c in statics) { emit("${names.type(c.type)}${writer.nameOf(c)};"); }
            emit("} gp_statics;");
        }
        open("static void *gp_statics_copy(gp_copier *c)");
        if (statics.length > 0) {
            emit("gp_statics *s = malloc(sizeof *s);");
            emit("if (!s) gp_panic(NULL, \"mémoire insuffisante\");");
            for (let c in statics) {
                let name = writer.nameOf(c);
                emit("s->${name} = ${name};");
                remap(c.type, "s->${name}", c.isWeak());
            }
        }
        emit("return ${if (statics.length > 0) "s" else "NULL"};");
        close();
        open("static void gp_statics_install(void *copy)");
        if (statics.length > 0) {
            emit("gp_statics *s = copy;");
            for (let c in statics) { emit("${writer.nameOf(c)} = s->${writer.nameOf(c)};"); }
            emit("free(s);");
        }
        close();
    }

    method open(header: string) {
        emit("${header} {");
        writer.out.indent();
    }

    method close() {
        writer.out.unindent();
        emit("}\n");
    }
}

// Les adresses du C ne sont pas des références comptées, mais ne passent pas telles quelles d'une tâche à l'autre.
private method(bool) needsCopy(type: Type) { return hasRefs(type) || holdsAddress(type) || holdsLink(type); }

// Ce que le langage fournit garde aussi des adresses, qui savent se recopier : voir gp_share_GpTask, par exemple.
private method(bool) holdsLink(type: Type) {
    return match (type.shape) {
        Foreign => true;
        Nullable(base) => holdsLink(base);
        else => false;      // jamais dans une struct
    };
}

