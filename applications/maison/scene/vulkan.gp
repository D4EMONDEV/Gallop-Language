// Parler à la carte graphique, avec Vulkan. Ce fichier sert à scene.gp et à card.gp : un programme n'en a pas besoin.
//
// Vulkan reçoit ses demandes dans des struct du C pleines d'adresses. Notes les écrit en mémoire, et les y laisse le temps de l'appel : `form` donne
// la taille de chaque champ, 4 ou 8 octets, et `values` ce qu'il contient. Les numéros viennent de vulkan_core.h.
import scene;

extern "libvulkan.so.1" {
    private class VkInstance;
    class VkDevice;
    private method(int32) vkCreateInstance(about: int, none: int, to: VkInstance?[]);
    private method vkDestroyInstance(i: VkInstance, none: int);
    private method(int32) vkEnumeratePhysicalDevices(i: VkInstance, count: uint32[], to: int64[]);
    private method vkGetPhysicalDeviceProperties(card: int, to: uint8[]);
    private method vkGetPhysicalDeviceFeatures(card: int, to: uint32[]);
    private method vkGetPhysicalDeviceQueueFamilyProperties(card: int, count: uint32[], to: uint32[]);
    private method vkGetPhysicalDeviceMemoryProperties(card: int, to: uint32[]);
    private method(int32) vkCreateDevice(card: int, about: int, none: int, to: VkDevice?[]);
    private method vkDestroyDevice(d: VkDevice, none: int);
    private method vkGetDeviceQueue(d: VkDevice, family: int, i: int, to: int64[]);

    private method(int32) vkAllocateMemory(d: VkDevice, about: int, none: int, to: int64[]);
    private method vkFreeMemory(d: VkDevice, memory: int, none: int);
    private method(int32) vkMapMemory(d: VkDevice, memory: int, from: int, size: int, flags: int, to: int64[]);
    private method(int32) vkCreateBuffer(d: VkDevice, about: int, none: int, to: int64[]);
    private method vkDestroyBuffer(d: VkDevice, buffer: int, none: int);
    private method vkGetBufferMemoryRequirements(d: VkDevice, buffer: int, to: int64[]);
    private method(int32) vkBindBufferMemory(d: VkDevice, buffer: int, memory: int, at: int);
    private method(int32) vkCreateImage(d: VkDevice, about: int, none: int, to: int64[]);
    private method vkDestroyImage(d: VkDevice, image: int, none: int);
    private method vkGetImageMemoryRequirements(d: VkDevice, image: int, to: int64[]);
    private method(int32) vkBindImageMemory(d: VkDevice, image: int, memory: int, at: int);
    private method(int32) vkCreateImageView(d: VkDevice, about: int, none: int, to: int64[]);
    private method vkDestroyImageView(d: VkDevice, view: int, none: int);
    private method(int32) vkCreateSampler(d: VkDevice, about: int, none: int, to: int64[]);
    private method vkDestroySampler(d: VkDevice, sampler: int, none: int);

    private method(int32) vkCreateDescriptorSetLayout(d: VkDevice, about: int, none: int, to: int64[]);
    private method vkDestroyDescriptorSetLayout(d: VkDevice, form: int, none: int);
    private method(int32) vkCreateDescriptorPool(d: VkDevice, about: int, none: int, to: int64[]);
    private method vkDestroyDescriptorPool(d: VkDevice, pool: int, none: int);
    private method(int32) vkAllocateDescriptorSets(d: VkDevice, about: int, to: int64[]);
    private method vkUpdateDescriptorSets(d: VkDevice, count: int, writes: int, copies: int, none: int);
    private method(int32) vkCreatePipelineLayout(d: VkDevice, about: int, none: int, to: int64[]);
    private method vkDestroyPipelineLayout(d: VkDevice, form: int, none: int);
    private method(int32) vkCreateShaderModule(d: VkDevice, about: int, none: int, to: int64[]);
    private method vkDestroyShaderModule(d: VkDevice, shader: int, none: int);
    private method(int32) vkCreateGraphicsPipelines(d: VkDevice, cache: int, count: int, about: int, none: int, to: int64[]);
    private method(int32) vkCreateComputePipelines(d: VkDevice, cache: int, count: int, about: int, none: int, to: int64[]);
    private method vkDestroyPipeline(d: VkDevice, pipeline: int, none: int);

    private method(int32) vkCreateCommandPool(d: VkDevice, about: int, none: int, to: int64[]);
    private method vkDestroyCommandPool(d: VkDevice, pool: int, none: int);
    private method(int32) vkResetCommandPool(d: VkDevice, pool: int, flags: int);
    private method(int32) vkAllocateCommandBuffers(d: VkDevice, about: int, to: int64[]);
    private method(int32) vkBeginCommandBuffer(orders: int, about: int);
    private method(int32) vkEndCommandBuffer(orders: int);
    private method(int32) vkQueueSubmit2(queue: int, count: int, about: int, fence: int);
    private method(int32) vkQueueWaitIdle(queue: int);

    private method vkCmdPipelineBarrier2(orders: int, about: int);
    private method vkCmdCopyBuffer(orders: int, from: int, to: int, count: int, about: int);
    private method vkCmdFillBuffer(orders: int, buffer: int, at: int, size: int, value: int);
    private method vkCmdCopyBufferToImage(orders: int, buffer: int, image: int, layout: int, count: int, about: int);
    private method vkCmdBlitImage(orders: int, from: int, layoutFrom: int, to: int, layoutTo: int, count: int, about: int, filter: int);
    private method vkCmdBeginRendering(orders: int, about: int);
    private method vkCmdEndRendering(orders: int);
    private method vkCmdSetViewport(orders: int, first: int, count: int, about: int);
    private method vkCmdSetScissor(orders: int, first: int, count: int, about: int);
    private method vkCmdSetDepthWriteEnable(orders: int, isOn: int);
    private method vkCmdBindPipeline(orders: int, point: int, pipeline: int);
    private method vkCmdBindDescriptorSets(orders: int, point: int, form: int, first: int, count: int, sets: int64[], moves: int, none: int);
    private method vkCmdPushConstants(orders: int, form: int, stages: int, at: int, size: int, values: float[]);
    private method vkCmdBindVertexBuffers(orders: int, first: int, count: int, buffers: int64[], places: int64[]);
    private method vkCmdBindIndexBuffer(orders: int, buffer: int, at: int, kind: int);
    private method vkCmdDraw(orders: int, count: int, times: int, first: int, firstTime: int);
    private method vkCmdDrawIndexed(orders: int, count: int, times: int, first: int, corner: int, firstTime: int);
    private method vkCmdDispatch(orders: int, x: int, y: int, z: int);
}

extern "libc.so.6" {
    private method(int32) gettid();
    private method(int64) malloc(size: int);
    private method free(at: int);
    private method memcpy(to: int, from: uint8[], size: int);
    private method memcpy(to: int, from: float[], size: int);
    private method memcpy(to: int64[], from: int, size: int);
    private method memcpy(to: float[], from: int, size: int);
    private method memmove(to: int, from: uint32[], size: int);
}

// --- Ce que Vulkan lit ---

class Notes {
    private let places: int[] = [];

    destructor() { for (let p in places) { free(p); } }

    // Laisse ces octets en mémoire, et donne leur adresse.
    method(int) keep(bytes: int[]) {
        let at = malloc(max(bytes.length, 1));
        memcpy(at, bytes, bytes.length);
        places.push(at);
        return at;
    }

    method(int) text(s: string) { return keep((s + "\0").toBytes()); }

    // Plusieurs struct de cette forme, l'une derrière l'autre.
    method(int) pack(form: string, values: int[]) {
        if (values.length % form.length != 0) { throw SceneError { message: "forme « ${form} », ${values.length} valeurs" }; }
        let bytes: int[] = [];
        for (let i, v in values) {
            let size = if (form[i % form.length] == '8') 8 else 4;
            while (bytes.length % size != 0) { bytes.push(0); }
            bytes.pushLittleInt(v, size);
            if (i % form.length == form.length - 1 && form.contains("8")) { while (bytes.length % 8 != 0) { bytes.push(0); } }
        }
        return keep(bytes);
    }

    // Une demande : son numéro, l'adresse d'une suite ou 0, puis ses champs.
    method(int) ask(kind: int, form: string, values: int[]) { return ask(kind, 0, form, values); }
    method(int) ask(kind: int, next: int, form: string, values: int[]) { return pack("48" + form, [kind, next] + values); }
}

// Un nombre à virgule, tel qu'il s'écrit dans un champ de 4 octets.
method(int) bits(x: double) {
    let b: int[] = [];
    b.pushLittleDouble(x, 4);
    return b.littleIntAt(0, 4);
}

// Les 16 nombres d'un shader, « values ».
method(float[]) sixteen(values: double[]) {
    if (values.length > 16) { throw SceneError { message: "un shader reçoit 16 nombres au plus dans « values », pas ${values.length}" }; }
    let t: float[] = [];
    for (let i in 0..<16) { t.push(if (i < values.length) float(values[i]) else 0); }
    return t;
}

private method sure(code: int) {
    if (code >= 0) { return; }
    throw SceneError { message: match (code) {
        -1, -2 => "la carte graphique n'a plus assez de mémoire";
        -4 => "la carte graphique ne répond plus : un shader tourne peut-être sans fin";
        else => "la carte graphique refuse une demande (erreur ${code} de Vulkan)";
    } };
}

private method(int) made(call: (int[]) => int) {
    let to = [0];
    sure(call(to));
    return to[0];
}

// --- La carte ---

private let NEEDED = 1 << 22 | 3 << 12;     // Vulkan 1.3

private let IS_VISIBLE = 6;                 // des sortes de mémoire : le programme y écrit directement
private let IS_CACHED = 8;                  // et la relit vite
private let IS_NEAR = 1;                    // la plus rapide pour la carte

class Card {
    private let instance: VkInstance;
    let device: VkDevice;
    let name: string;
    let canSmooth: bool;                    // une image vue de biais reste nette
    let largest: int;                       // le plus grand côté d'une image
    private let kinds: int[];               // les sortes de mémoire
    private let queue: int;
    private let pool: int;
    private let orders: int;
    private var open: Orders? = null;       // les ordres déjà écrits, que la carte n'a pas encore
    private var waiting: int = 0;
    private let task: int = gettid();
    private static var shared: Card? = null;

    // La carte de ce programme : tout ce qui s'en sert partage la même. Une tâche n'en reçoit qu'une copie, sans valeur : elle ouvre la sienne.
    static method(Card) get() {
        if (let c = shared && c.task == gettid()) { return c; }
        let c = Card();
        shared = c;
        return c;
    }

    constructor() {
        let n = Notes { };
        let app = n.ask(0, "84844", [n.text("scene"), 1, n.text("Gallop"), 1, NEEDED]);
        let open: VkInstance?[] = [null];
        if (vkCreateInstance(n.ask(1, "484848", [0, app, 0, 0, 0, 0]), 0, open) != 0) { throw SceneError { message: NO_CARD }; }
        instance = open[0]!;

        let count = [MOST];
        let cards = zeros(MOST);
        vkEnumeratePhysicalDevices(instance, count, cards);
        var best = 0;
        var rank = 0;
        var family = 0;
        for (let c in cards.slice(0, count[0])) {
            let r = rankOf(c);
            if (r <= rank) { continue; }
            family = familyOf(c) ?? continue;
            best = c;
            rank = r;
        }
        if (best == 0) { vkDestroyInstance(instance, 0); throw SceneError { message: if (count[0] == 0) NO_CARD else TOO_OLD }; }

        let about = zeros(1000);
        vkGetPhysicalDeviceProperties(best, about);
        name = about.slice(20, 20 + about.slice(20).indexOf(0)!).toText() ?? "";
        largest = about.littleIntAt(LIMITS + 4, 4);

        let can = zeros(55);                // tout ce que sait faire la carte, sauf surveiller chaque lecture : ce serait plus lent
        vkGetPhysicalDeviceFeatures(best, can);
        can[0] = 0;
        canSmooth = can[SMOOTH] == 1;
        let modern = n.ask(53, "444444444444444", [0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1]);       // ce que toute carte de Vulkan 1.3 sait faire
        let line = n.ask(2, "4448", [0, family, 1, n.pack("4", [bits(1)])]);
        let to: VkDevice?[] = [null];
        sure(vkCreateDevice(best, n.ask(3, modern, "44848488", [0, 1, line, 0, 0, 0, 0, n.pack("4", can)]), 0, to));
        let d = to[0]!;
        device = d;
        kinds = zeros(130);
        vkGetPhysicalDeviceMemoryProperties(best, kinds);
        let q = [0];
        vkGetDeviceQueue(d, family, 0, q);
        queue = q[0];
        let p = made(at => vkCreateCommandPool(d, n.ask(39, "44", [0, family]), 0, at));
        pool = p;
        orders = made(at => vkAllocateCommandBuffers(d, n.ask(40, "844", [p, 0, 1]), at));
    }

    destructor() {
        open = null;                        // des ordres jamais partis tiennent encore des réserves, à rendre avant la carte
        vkDestroyCommandPool(device, pool, 0);
        vkDestroyDevice(device, 0);
        vkDestroyInstance(instance, 0);
    }

    // De la mémoire où ranger ce que Vulkan décrit dans `needs` : sa taille, et les sortes qui conviennent.
    method(int) memory(needs: int[], wanted: int, liked: int) {
        for (let flags in [wanted | liked, wanted]) {
            for (let i in 0..<kinds[0]) {
                if (needs[2] >> i & 1 == 0 || kinds[1 + i * 2] & flags != flags) { continue; }
                return made(to => vkAllocateMemory(device, Notes { }.ask(5, "84", [needs[0], i]), 0, to));
            }
        }
        throw SceneError { message: "la carte graphique n'a pas la mémoire qu'il faut" };
    }

    // Ajoute ces ordres à ceux que la carte recevra au prochain run : plusieurs calculs de suite ne l'attendent ainsi qu'une fois.
    method later(write: (Orders) => void) {
        let o = current();
        write(o);
        o.settle();
        waiting++;
        if (waiting >= MOST_WAITING) { run(o => { }); }
    }

    private method(Orders) current() {
        if (let o = open) { return o; }
        let n = Notes { };
        sure(vkResetCommandPool(device, pool, 0));
        sure(vkBeginCommandBuffer(orders, n.ask(42, "48", [1, 0])));
        let o = Orders { code: orders, notes: n };
        open = o;
        return o;
    }

    // Ajoute ces ordres, envoie le tout à la carte, et attend qu'elle ait fini.
    method run(write: (Orders) => void) {
        let o = current();
        open = null;
        waiting = 0;
        let n = o.notes;
        write(o);
        sure(vkEndCommandBuffer(orders));
        let sent = n.ask(1000314006, "84", [orders, 0]);
        sure(vkQueueSubmit2(queue, 1, n.ask(1000314004, "4484848", [0, 0, 0, 1, sent, 0, 0]), 0));
        sure(vkQueueWaitIdle(queue));
    }

    // Un shader. `code` est ce que contient un fichier .spv.
    method(Kept) shader(code: int[]) {
        let n = Notes { };
        return keep(Sort.Shader, made(to => vkCreateShaderModule(device, n.ask(16, "488", [0, code.length, n.keep(code)]), 0, to)));
    }

    // Comment une image se regarde : elle se répète, et reste nette de biais si ses pixels ne doivent pas se voir.
    method(Kept) sampler(isSmooth: bool) {
        let slanted = isSmooth && canSmooth;
        return keep(Sort.Sampler, made(to => vkCreateSampler(device, Notes { }.ask(31, "4444444444444444", [0, if (isSmooth) 1 else 0, 1, 1, 0, 0, 0, 0,
            if (slanted) 1 else 0, bits(if (slanted) 8 else 1), 0, 0, 0, bits(16), 0, 0]), 0, to)));
    }

    // Un autre, qui ne répète que d'un côté à l'autre, comme une image qui fait le tour ; ou pas du tout.
    method(Kept) edgeSampler(goesRound: bool) {
        return keep(Sort.Sampler, made(to => vkCreateSampler(device, Notes { }.ask(31, "4444444444444444", [0, 1, 1, 1, if (goesRound) 0 else 2, 2, 2, 0,
            0, bits(1), 0, 0, 0, bits(16), 0, 0]), 0, to)));
    }

    // Le même pour les ombres : il compare des distances, et tout est éclairé au-delà du bord.
    method(Kept) shadowSampler() {
        return keep(Sort.Sampler, made(to => vkCreateSampler(device, Notes { }.ask(31, "4444444444444444", [0, 1, 1, 0, 3, 3, 3, 0,
            0, bits(1), 1, 3, 0, 0, 4, 0]), 0, to)));
    }

    // Ce qu'un shader reçoit, dans l'ordre de ses « binding », et les étapes qui s'en servent.
    method(Kept) form(kinds: int[], stages: int) {
        let n = Notes { };
        let list: int[] = [];
        for (let i, kind in kinds) { list.pushAll([i, kind, 1, stages, 0]); }
        return keep(Sort.Form, made(to => vkCreateDescriptorSetLayout(device, n.ask(32, "448", [0, kinds.length, n.pack("44448", list)]), 0, to)));
    }

    // Toutes les tables d'un shader, une par « set », et la place des nombres donnés directement à chaque étape : l'étape, où ils commencent, combien.
    method(Kept) forms(all: Kept[], values: int[]) {
        let n = Notes { };
        let list = n.pack("8", all.map(f => f.code));
        return keep(Sort.Forms, made(to => vkCreatePipelineLayout(device, n.ask(30, "44848", [0, all.length, list, values.length / 3, n.pack("444", values)]), 0, to)));
    }

    // Une façon de dessiner. Pour les ombres, seules les distances comptent, et les shaders le savent par leur constante 0 ; `fragment` ne sert alors qu'à
    // trouver les trous d'une image.
    method(Kept) drawing(vertex: Kept, fragment: Kept?, forms: Kept, from: From, isAdded: bool, isShadow: bool) {
        let n = Notes { };
        let name = n.text("main");
        let told = n.pack("4888", [1, n.pack("448", [0, 0, 4]), 4, n.pack("4", [if (isShadow) 1 else 0])]);
        let stages = [18, 0, 0, 1, vertex.code, name, told];
        if (fragment != null) { stages.pushAll([18, 0, 0, 16, fragment.code, name, 0]); }
        let colors = if (isShadow) 0 else 1;
        let format = n.ask(1000044002, "44844", [0, colors, n.pack("4", [LIGHTS]), DEPTHS, 0]);
        // Un coin après l'autre, un solide après l'autre, et pour un personnage, ses os après chaque coin. Des points n'ont pas de coins.
        let bindings: int[] = [];
        let fields: int[] = [];
        if (from != From.Points) {
            bindings.pushAll([0, CORNER_SIZE, 0]);
            fields.pushAll([0, 0, 106, 0, 1, 0, 106, 12, 2, 0, 103, 24]);
        }
        bindings.pushAll([1, SOLID_SIZE, 1]);
        for (let i in 0..<SOLID_SIZE / 16) { fields.pushAll([3 + i, 1, 109, i * 16]); }
        if (from == From.Bones) {
            bindings.pushAll([2, BONES_SIZE, 0]);
            fields.pushAll([10, 2, 109, 0, 11, 2, 109, 16]);
        }
        let blend = n.pack("44444444", [1, if (isAdded) 1 else 6, if (isAdded) 1 else 7, 0, 1, 7, 0, 15]);      // selon l'opacité, ou en ajoutant la lumière
        let about = n.ask(28, format, "44" + "8888888888" + "88484", [0, stages.length / 7, n.pack("4844888", stages),
            n.ask(19, "44848", [0, bindings.length / 3, n.pack("444", bindings), fields.length / 4, n.pack("4444", fields)]),
            n.ask(20, "444", [0, 3, 0]), 0,
            n.ask(22, "44848", [0, 1, 0, 1, 0]),
            n.ask(23, "44444444444", [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, bits(1)]),
            n.ask(24, "4444844", [0, if (isShadow) 1 else SAMPLES, 0, 0, 0, if (from == From.Points && !isAdded && !isShadow) 1 else 0, 0]),
            n.ask(25, "4444444444444444444444", [0, 1, 1, if (isShadow) 1 else 4, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, bits(1)]),
            n.ask(26, "444484444", [0, 0, 0, colors, blend, 0, 0, 0, 0]),
            n.ask(27, "448", [0, 3, n.pack("4", [0, 1, 1000267007])]),              // la taille du dessin, et s'il cache ce qui est derrière
            forms.code, 0, 0, 0, 0]);
        return keep(Sort.Pipeline, made(to => vkCreateGraphicsPipelines(device, 0, 1, about, 0, to)));
    }

    // Une façon de calculer.
    method(Kept) computing(shader: Kept, forms: Kept) {
        let n = Notes { };
        let about = n.pack("4844" + "4844888" + "884", [29, 0, 0, 0, 18, 0, 0, 0x20, shader.code, n.text("main"), 0, forms.code, 0, 0]);
        return keep(Sort.Pipeline, made(to => vkCreateComputePipelines(device, 0, 1, about, 0, to)));
    }

    private method(Kept) keep(sort: Sort, code: int) { return Kept(device, sort, code); }
}

private let CORNER_SIZE = 32;               // un coin : sa place, vers où il regarde, et sa place sur l'image, en nombres de 4 octets
let SOLID_SIZE = 112;                       // un solide : voir corner.glsl
let BONES_SIZE = 32;                        // les quatre os qui tirent un coin, puis la force de chacun
private let MOST_WAITING = 100;             // au-delà, les ordres partent sans attendre la fin
let SAMPLES = 4;                            // chaque pixel est calculé en 4 points, pour des bords lisses

// D'où viennent les coins : d'un modèle, d'un modèle qui a des os, ou d'une liste de la carte.
enum From { Model, Bones, Points }

enum Sort { Shader, Sampler, Form, Forms, Pipeline }

// Un petit objet de Vulkan, rendu quand plus rien ne s'en sert.
class Kept {
    private let device: VkDevice;
    private let sort: Sort;
    let code: int;

    constructor(device: VkDevice, sort: Sort, code: int) {
        this.device = device;
        this.sort = sort;
        this.code = code;
    }

    destructor() {
        match (sort) {
            Shader => vkDestroyShaderModule(device, code, 0);
            Sampler => vkDestroySampler(device, code, 0);
            Form => vkDestroyDescriptorSetLayout(device, code, 0);
            Forms => vkDestroyPipelineLayout(device, code, 0);
            Pipeline => vkDestroyPipeline(device, code, 0);
        }
    }
}

// Ce que l'on donne à un shader : des nombres, les réglages d'une image, ou une image à regarder.
let NUMBERS = 7;
let FRAME = 6;
let LOOK = 1;
let WRITE = 3;

enum Given { Bytes(kind: int, store: Store), Picture(sheet: Sheet, sampler: Kept), Blank(sheet: Sheet) }

// Une table remplie : le shader y trouve chaque chose à son numéro.
class Table {
    private let device: VkDevice;
    private let pool: int;
    private let given: Given[];             // gardés aussi longtemps qu'elle
    let code: int;

    constructor(card: Card, form: Kept, given: Given[]) {
        let d = card.device;
        device = d;
        this.given = given;
        let n = Notes { };
        let room = n.pack("44", [NUMBERS, given.length, FRAME, given.length, LOOK, given.length, WRITE, given.length]);
        let p = made(to => vkCreateDescriptorPool(d, n.ask(33, "4448", [0, 1, 4, room]), 0, to));
        pool = p;
        let c = made(to => vkAllocateDescriptorSets(d, n.ask(34, "848", [p, 1, n.pack("8", [form.code])]), to));
        code = c;
        for (let i, g in given) {
            let write = match (g) {
                Bytes(kind, store) => n.ask(35, "84444888", [c, i, 0, 1, kind, 0, n.pack("888", [store.code, 0, -1]), 0]);
                Picture(sheet, sampler) => n.ask(35, "84444888", [c, i, 0, 1, LOOK, n.pack("884", [sampler.code, sheet.view, READY]), 0, 0]);
                Blank(sheet) => n.ask(35, "84444888", [c, i, 0, 1, WRITE, n.pack("884", [0, sheet.view, WRITTEN]), 0, 0]);
            };
            vkUpdateDescriptorSets(d, 1, write, 0, 0);
        }
    }

    destructor() { vkDestroyDescriptorPool(device, pool, 0); }
}

private let NO_CARD = "aucune carte graphique ne répond à Vulkan : il manque sans doute son pilote, « mesa-vulkan-drivers » sur Ubuntu et Debian";
private let TOO_OLD = "la carte graphique, ou son pilote, est trop ancienne : il faut Vulkan 1.3";
private let MOST = 16;                      // combien de cartes sont regardées, et combien de files d'ordres pour chacune
private let LIMITS = 296;                   // la place des limites dans VkPhysicalDeviceProperties
private let SMOOTH = 19;                    // celle de samplerAnisotropy dans VkPhysicalDeviceFeatures

private method(int[]) zeros(count: int) {
    let t: int[] = [];
    for (let i in 0..<count) { t.push(0); }
    return t;
}

// Une vraie carte passe devant celle du processeur, puis devant un logiciel qui l'imite.
private method(int) rankOf(card: int) {
    let about = zeros(1000);
    vkGetPhysicalDeviceProperties(card, about);
    if (about.littleIntAt(0, 4) < NEEDED) { return 0; }
    return match (about.littleIntAt(16, 4)) { 2 => 5; 1 => 4; 3 => 3; 4 => 2; else => 1; };
}

// Parmi ses files d'ordres, une qui sait dessiner et calculer.
private method(int?) familyOf(card: int) {
    let count = [MOST];
    let all = zeros(MOST * 6);
    vkGetPhysicalDeviceQueueFamilyProperties(card, count, all);
    for (let i in 0..<count[0]) { if (all[i * 6] & 3 == 3) { return i; } }
    return null;
}

// --- La mémoire ---

let FOR_CORNERS = 0x80;                     // à quoi sert une réserve
let FOR_FACES = 0x40;
let FOR_NUMBERS = 0x20;
let FOR_FRAME = 0x10;
let FOR_COPY = 1;
let FOR_FILL = 2;

// Qui se sert surtout d'une réserve : le programme y écrit, il la relit, ou la carte la garde pour elle.
enum Home { Written, Read, Card }

// Une réserve d'octets.
class Store {
    private let device: VkDevice;
    private let memory: int;
    private let at: int;
    let code: int;
    let size: int;

    constructor(card: Card, size: int, use: int, home: Home) {
        let d = card.device;
        device = d;
        this.size = size;
        let b = made(to => vkCreateBuffer(d, Notes { }.ask(12, "484448", [0, size, use, 0, 0, 0]), 0, to));
        code = b;
        let needs = [0, 0, 0];
        vkGetBufferMemoryRequirements(d, b, needs);
        let isSeen = home != Home.Card;
        let m = card.memory(needs, if (isSeen) IS_VISIBLE else IS_NEAR, match (home) { Written => IS_NEAR; Read => IS_CACHED; Card => 0; });
        memory = m;
        sure(vkBindBufferMemory(d, b, m, 0));
        at = if (isSeen) made(to => vkMapMemory(d, m, 0, size, 0, to)) else 0;
    }

    destructor() {
        vkDestroyBuffer(device, code, 0);
        vkFreeMemory(device, memory, 0);
    }

    method put(from: float[], place: int) { memcpy(at + place, from, from.length * 4); }
    method putInts(from: int[], place: int) { memmove(at + place, from, from.length * 4); }
    method takeInts(to: int[]) { memcpy(to, at, to.length * 8); }
    method take(to: float[]) { memcpy(to, at, to.length * 4); }
}

let LIGHTS = 97;                            // une lumière, qui peut dépasser 1 : quatre nombres à virgule de 2 octets
let COLORS = 44;                            // les pixels d'une image : bleu, vert, rouge, opacité, un octet chacun
let DEPTHS = 126;                           // ou une distance

let TO_DRAW = 0x10;                         // à quoi sert une image
let TO_LOOK = 4;
let TO_MEASURE = 0x20;
let TO_COPY = 3;
let TO_WRITE = 8;

// Une image dans la mémoire de la carte.
class Sheet {
    private let device: VkDevice;
    private let memory: int;
    let code: int;
    let view: int;
    let width: int;
    let height: int;
    let levels: int;                        // elle, puis deux fois plus petite, quatre fois...
    let isDepth: bool;
    var layout: int = 0;                    // comment elle est rangée : Vulkan veut le savoir à chaque usage

    constructor(card: Card, width: int, height: int, format: int, use: int, samples: int, levels: int) {
        let d = card.device;
        device = d;
        this.width = width;
        this.height = height;
        this.levels = levels;
        let aspect = if (format == DEPTHS) 2 else 1;
        isDepth = format == DEPTHS;
        let n = Notes { };
        let i = made(to => vkCreateImage(d, n.ask(14, "444444444444484", [0, 1, format, width, height, 1, levels, 1, samples, 0, use, 0, 0, 0, 0]), 0, to));
        code = i;
        let needs = [0, 0, 0];
        vkGetImageMemoryRequirements(d, i, needs);
        let m = card.memory(needs, 0, IS_NEAR);
        memory = m;
        sure(vkBindImageMemory(d, i, m, 0));
        view = made(to => vkCreateImageView(d, n.ask(15, "4844444444444", [0, i, 1, format, 0, 0, 0, 0, aspect, 0, levels, 0, 1]), 0, to));
    }

    destructor() {
        vkDestroyImageView(device, view, 0);
        vkDestroyImage(device, code, 0);
        vkFreeMemory(device, memory, 0);
    }
}

// --- Les ordres ---

let WRITTEN = 1;                            // les rangements d'une image : un calcul y écrit,
let DRAWN = 2;                              // la carte y dessine,
let MEASURED = 3;                           // y note des distances,
let READY = 5;                              // la regarde,
private let TAKEN = 6;                      // la copie ailleurs,
private let FILLED = 7;                     // ou y copie quelque chose

let PAINT = 0;                              // un ordre concerne le dessin, ou le calcul
let COUNT = 1;

private let ANYTHING = 0x10000;             // toutes les étapes, et toutes les lectures et écritures
private let ANY_USE = 0x18000;

// La suite d'ordres en cours d'écriture.
class Orders {
    let code: int;
    let notes: Notes;
    // Ce dont elle se sert ne doit pas disparaître avant que la carte ait fini.
    private let tables: Table[] = [];
    private let stores: Store[] = [];
    private let others: Kept[] = [];

    // Copie toute cette réserve dans l'autre, ou un morceau.
    method copy(from: Store, to: Store) { copy(from, 0, to, 0, from.size); }
    method copy(from: Store, at: int, to: Store, there: int, size: int) {
        stores.pushAll([from, to]);
        vkCmdCopyBuffer(code, from.code, to.code, 1, notes.pack("8", [at, there, size]));
    }
    method empty(s: Store) { stores.push(s); vkCmdFillBuffer(code, s.code, 0, s.size, 0); }

    // Change le rangement de cette image, une fois fini ce qui s'en servait.
    method move(s: Sheet, layout: int) {
        moveLevels(s, s.layout, layout, 0, s.levels);
        s.layout = layout;
    }

    private method moveLevels(s: Sheet, from: int, to: int, first: int, count: int) {
        let about = notes.ask(1000314002, "88884444844444", [ANYTHING, ANY_USE, ANYTHING, ANY_USE, from, to, 0, 0, s.code,
            if (s.isDepth) 2 else 1, first, count, 0, 1]);
        vkCmdPipelineBarrier2(code, notes.ask(1000314003, "4484848", [0, 0, 0, 0, 0, 1, about]));
    }

    // Ce que la carte vient d'écrire est prêt pour la suite, et pour le programme.
    method settle() {
        let about = notes.ask(1000314000, "8888", [ANYTHING, ANY_USE, ANYTHING | 0x4000, ANY_USE | 0x2000]);
        vkCmdPipelineBarrier2(code, notes.ask(1000314003, "4484848", [0, 1, about, 0, 0, 0, 0]));
    }

    // Remplit une image avec ces pixels, puis en tire les plus petites.
    method fill(s: Sheet, from: Store) {
        move(s, FILLED);
        vkCmdCopyBufferToImage(code, from.code, s.code, FILLED, 1, notes.pack("84444444444444", [0, 0, 0, 1, 0, 0, 1, 0, 0, 0, s.width, s.height, 1, 0]));
        reduce(s);
    }

    // Remplit une image avec une autre, puis en tire les plus petites.
    method fill(s: Sheet, from: Sheet) {
        move(from, TAKEN);
        move(s, FILLED);
        let whole = (x: Sheet) => [1, 0, 0, 1, 0, 0, 0, x.width, x.height, 1];
        vkCmdBlitImage(code, from.code, TAKEN, s.code, FILLED, 1, notes.pack("4", whole(from) + whole(s)), 1);
        reduce(s);
    }

    // Tire d'une image celles qui sont deux fois plus petites, quatre fois...
    method reduce(s: Sheet) {
        move(s, FILLED);
        for (let i in 1..<s.levels) {
            moveLevels(s, FILLED, TAKEN, i - 1, 1);
            let whole = (k: int) => [1, k, 0, 1, 0, 0, 0, max(s.width >> k, 1), max(s.height >> k, 1), 1];
            vkCmdBlitImage(code, s.code, TAKEN, s.code, FILLED, 1, notes.pack("4", whole(i - 1) + whole(i)), 1);
        }
        if (s.levels > 1) { moveLevels(s, TAKEN, READY, 0, s.levels - 1); }
        moveLevels(s, FILLED, READY, s.levels - 1, 1);
        s.layout = READY;
    }

    // Commence à dessiner sur ce fond. `colors` a plusieurs points par pixel, et `to` reçoit leur moyenne. Sans eux, seules les distances sont gardées.
    // `isNext` continue le dessin d'avant, et `isLast` dit que rien ne suivra.
    method begin(colors: Sheet?, to: Sheet?, depths: Sheet, back: double[], isNext: bool, isLast: bool) {
        let start = if (isNext) 0 else 1;
        var count = 0;
        var target = 0;
        if (let c = colors && let t = to) {
            count = 1;
            target = notes.ask(1000044001, "84484444444", [c.view, DRAWN, 2, t.view, DRAWN, start, if (isLast) 1 else 0] + back.map(x => bits(x)));
        }
        let far = if (colors == null) 1 else 0;     // pour les ombres, 1 est loin ; pour la scène, c'est 0 : les distances y sont plus précises
        let measure = notes.ask(1000044001, "84484444444", [depths.view, MEASURED, 0, 0, 0, start, if (colors != null && isLast) 1 else 0, bits(far), 0, 0, 0]);
        vkCmdBeginRendering(code, notes.ask(1000044000, "44444444888", [0, 0, 0, depths.width, depths.height, 1, 0, count, target, measure, 0]));
        vkCmdSetViewport(code, 0, 1, notes.pack("4", [0, 0, bits(depths.width), bits(depths.height), 0, bits(1)]));
        vkCmdSetScissor(code, 0, 1, notes.pack("4", [0, 0, depths.width, depths.height]));
        hides(true);
    }

    method end() { vkCmdEndRendering(code); }

    // Ce qui est dessiné cache-t-il ce qui est derrière ?
    method hides(isOn: bool) { vkCmdSetDepthWriteEnable(code, if (isOn) 1 else 0); }

    method use(kind: int, pipeline: Kept) { others.push(pipeline); vkCmdBindPipeline(code, kind, pipeline.code); }
    method give(kind: int, forms: Kept, place: int, table: Table) {
        tables.push(table);
        vkCmdBindDescriptorSets(code, kind, forms.code, place, 1, [table.code], 0, 0);
    }
    method tell(forms: Kept, stages: int, at: int, values: float[]) { vkCmdPushConstants(code, forms.code, stages, at, values.length * 4, values); }

    method corners(corners: Store, solids: Store, faces: Store) {
        vkCmdBindVertexBuffers(code, 0, 2, [corners.code, solids.code], [0, 0]);
        vkCmdBindIndexBuffer(code, faces.code, 0, 1);
    }
    method bones(bones: Store) { vkCmdBindVertexBuffers(code, 2, 1, [bones.code], [0]); }
    method solids(solids: Store) { vkCmdBindVertexBuffers(code, 1, 1, [solids.code], [0]); }

    // Dessine `times` solides à partir du numéro `firstTime`, chacun avec `count` coins à partir de `first`.
    method draw(first: int, count: int, firstTime: int, times: int) { vkCmdDrawIndexed(code, count, times, first, 0, firstTime); }

    // Sans modèle : le shader trouve lui-même la place de chaque coin. Ici, un seul solide de ce numéro, et `count` coins.
    method scatter(count: int, times: int, firstTime: int) { vkCmdDraw(code, count, times, 0, firstTime); }

    method compute(x: int, y: int) { vkCmdDispatch(code, x, y, 1); }
}
