// --- Fonctions de calcul ---------------------------------------------------------------------------------
// Sinus, logarithme, puissance... Chaque calcul se ramène à un tout petit nombre, grâce à une table, puis à quelques additions. Pour que
// le dernier chiffre soit juste, les étapes qui comptent gardent deux nombres : le résultat, et ce que son arrondi a laissé de côté, rangé
// dans Engine.rest.

// a + b, et ce que l'arrondi a laissé.
private method(double) addExact(a: double, b: double) {
    let sum = a + b;
    let part = sum - a;
    Engine.rest = a - (sum - part) + (b - part);
    return sum;
}

private method(double) timesExact(a: double, b: double) {
    let product = a * b;
    let m = 134217729.0 * a;
    let n = 134217729.0 * b;
    let ah = m - (m - a);           // la moitié des chiffres de a, puis le reste
    let bh = n - (n - b);
    let al = a - ah;
    let bl = b - bh;
    Engine.rest = al * bl - (product - ah * bh - al * bh - ah * bl);
    return product;
}

// (a + al) / (b + bl).
private method(double) divideExact(a: double, al: double, b: double, bl: double) {
    let q = a / b;
    let p = timesExact(q, b);
    let more = (a - p - Engine.rest + al - q * bl) / b;
    return addExact(q, more);
}

// 2 puissance n, tant que ce n'est pas trop petit.
private method(double) powerOfTwo(n: int) { return realOf(n + 1023 << 52); }

// --- Sinus et cosinus ---

private let SINES = [       // de 0 à un quart de tour, par 64e de demi-tour
    0.0, 0.0, 0.049067674327418015, -6.79610372051828e-19, 0.0980171403295606, -1.634582362244256e-18, 0.14673047445536175,
    3.726947147046568e-18, 0.19509032201612828, -7.991079068461731e-18, 0.2429801799032639, -8.751431529719663e-18, 0.2902846772544624,
    -1.892797870777425e-17, 0.33688985339222005, -4.200094003347509e-19, 0.3826834323650898, -1.0050772696461588e-17, 0.4275550934302821,
    9.411189816295473e-18, 0.47139673682599764, 6.516678136069013e-18, 0.5141027441932218, -4.5712707523615624e-17, 0.5555702330196022,
    4.709410940561677e-17, 0.5956993044924334, -1.3438641936579467e-17, 0.6343932841636455, 1.0420901929280035e-17, 0.6715589548470184,
    -4.048903774929669e-17, 0.7071067811865476, -4.833646656726457e-17, 0.7409511253549591, -1.4708616952297345e-17, 0.773010453362737,
    -3.256590703364977e-17, 0.8032075314806449, -3.306060980481491e-17, 0.8314696123025452, 1.4073856984728024e-18, 0.8577286100002721,
    -4.818344793633662e-17, 0.881921264348355, -1.9843248405890562e-17, 0.9039892931234433, -6.609754468748431e-18, 0.9238795325112867,
    1.7645047084336677e-17, 0.9415440651830208, -2.789637954769834e-17, 0.9569403357322088, 4.05538698618757e-17, 0.970031253194544,
    1.8365300348428844e-17, 0.9807852804032304, 1.8546939997825006e-17, 0.989176509964781, -4.098730993704711e-17, 0.9951847266721969,
    -4.248691367830441e-17, 0.9987954562051724, -1.2291693337075465e-17, 1.0, -1.3e-79
];
private let TURNS = [       // les chiffres de 2 / pi, par groupes de 32 bits
    2734261102, 1313084713, 4230436817, 4113882560, 3680671129, 1011060801, 4266746795, 3736847713, 3072618042, 1112396512, 105459434,
    164729372, 4263373596, 2972297022, 3900847605, 784024708, 3919343654, 3026157121, 965858873, 2203269620, 2625920907, 3187222587,
    536385535, 3724908559, 4012839307, 1510632735, 1832287951, 667617719, 1330003814, 2657085997, 1965537991, 3957715323, 1023883767,
    2320667370, 1811636145, 529358088, 1443049542, 4235946923, 4040145952, 2599695901
];

// Le sinus de x, un quart de tour plus loin si `turn` vaut 32.
private method(double) sineOf(x: double, turn: int) {
    var count = 0;
    var t = x;
    var low = 0.0;
    if (abs(x) >= 400000.0) {
        count = turnsOf(x) * 32;
        t = Engine.angle;
        low = Engine.rest;
    }
    let more = round(t * 20.371832715762604);
    let n = double(more);
    count += more;
    let first = addExact(t - n * 0.049087385181337595, -(n * 3.1002924403070176e-11));    // sans arrondi : ces nombres finissent par des zéros
    let second = addExact(first, Engine.rest - n * -3.805328681524319e-20);
    t = addExact(second, Engine.rest + low - n * 9.074549918685502e-30);
    low = Engine.rest;
    let place = count + turn & 127;
    let half = place & 63;                              // la seconde moitié du tour est l'opposée de la première
    let i = if (half <= 32) half else 64 - half;
    let s = SINES[2 * i];
    let c = if (half <= 32) SINES[64 - 2 * i] else -SINES[64 - 2 * i];
    let cl = if (half <= 32) SINES[65 - 2 * i] else -SINES[65 - 2 * i];
    let square = t * t;
    let p = timesExact(c, t);
    let pl = Engine.rest + cl * t + c * low;
    let sum = addExact(s, p);
    let rest = Engine.rest + pl + SINES[2 * i + 1] - s * t * low
        - s * square * (0.5 - square * (1.0 / 24 - square * (1.0 / 720 - square / 40320)))
        - p * square * (1.0 / 6 - square * (1.0 / 120 - square / 5040));
    let result = addExact(sum, rest);
    if (place < 64) { return result; }
    Engine.rest = -Engine.rest;
    return -result;
}

// Un très grand angle : combien de quarts de tour, à 4 près ; ce qui reste va dans Engine.angle et Engine.rest. Seuls comptent les chiffres
// de 2 / pi qui donnent, une fois multipliés, moins de 4 quarts de tour.
private method(int) turnsOf(x: double) {
    let bits = bitsOf(x);
    let power = (bits >>> 52 & 0x7FF) - 1075;
    let whole = bits & (1 << 52) - 1 | 1 << 52;
    let first = if (power >= 2) (power - 2) / 32 else 0;
    // Le produit de 6 groupes de chiffres par `whole`, sur 256 bits : chaque part en a 32.
    let parts = firstBig();
    fillBytes(parts, 0, 128);
    for (let i in 0..5) {
        let word = TURNS[first + 5 - i];
        for (let k in 0..1) {
            let product = word * (whole >>> 32 * k & 0xFFFFFFFF);
            poke(parts + (i + k) * 8, peek(parts + (i + k) * 8) + (product & 0xFFFFFFFF));
            poke(parts + (i + k + 1) * 8, peek(parts + (i + k + 1) * 8) + (product >>> 32));
        }
    }
    var carry = 0;
    for (let i in 0..7) {
        let sum = peek(parts + i * 8) + carry;
        poke(parts + i * 8, sum & 0xFFFFFFFF);
        carry = sum >>> 32;
    }
    // La virgule est `point` bits au-dessus du début.
    let point = 192 + 32 * first - power;
    let count = bitsAt(parts, point) & 3;
    var high = bitsAt(parts, point - 62) & (1 << 62) - 1;           // les 62 premiers chiffres après la virgule, puis 62 autres
    var next = bitsAt(parts, point - 124) & (1 << 62) - 1;
    let isMore = high >> 61 != 0;                       // plus d'un demi : on part du quart de tour suivant
    if (isMore) {
        high = (1 << 62) - 1 - high;
        next = (1 << 62) - next;
    }
    let top = high >> 31 << 31;                         // assez court pour être exact
    let a = double(top) * powerOfTwo(-62);
    let part = addExact(a, double(high - top) * powerOfTwo(-62));
    let f = addExact(part, Engine.rest + double(next) * powerOfTwo(-124));
    let fl = Engine.rest;
    let p = timesExact(f, 1.5707963267948966);
    let angle = addExact(p, Engine.rest + f * 6.123233995736766e-17 + fl * 1.5707963267948966);
    let isOpposite = isMore != (x < 0.0);
    Engine.angle = if (isOpposite) -angle else angle;
    if (isOpposite) { Engine.rest = -Engine.rest; }
    let turns = if (isMore) count + 1 else count;
    return if (x < 0.0) -turns else turns;
}

// 64 bits de ce grand nombre, à partir de celui-ci.
private method(int) bitsAt(parts: int, at: int) {
    let i = at >> 5;
    let shift = at & 31;
    let low = peek(parts + i * 8) | peek(parts + (i + 1) * 8) << 32;
    return if (shift == 0) low else low >>> shift | peek(parts + (i + 2) * 8) << 64 - shift;
}

private method(double) sinReal(x: double) {
    if (abs(x) < 1e-8) { return x; }
    return if (abs(x) <= MAX_REAL) sineOf(x, 0) else 0.0 / 0.0 * x;
}
private method(double) cosReal(x: double) { return if (abs(x) <= MAX_REAL) sineOf(x, 32) else 0.0 / 0.0 * x; }
private method(double) tanReal(x: double) {
    if (abs(x) < 1e-8) { return x; }
    if (!(abs(x) <= MAX_REAL)) { return 0.0 / 0.0 * x; }
    let s = sineOf(x, 0);
    let sl = Engine.rest;
    let c = sineOf(x, 32);
    return divideExact(s, sl, c, Engine.rest);
}

// --- Angles ---

private let ARCS = [        // l'angle dont la tangente est 0/64, 1/64... 64/64
    0.0, 0.0, 0.015623728620476831, -4.913600136566304e-19, 0.031239833430268277, -1.188442711587748e-18, 0.046840712915969654,
    -1.655677442254952e-19, 0.06241880999595735, -1.5490756308295046e-18, 0.0779666338315423, 5.804551873143357e-18, 0.09347678115858947,
    -6.2844725995420954e-18, 0.10894195698986579, 6.8267122072409585e-18, 0.12435499454676144, -3.1253241424539383e-18,
    0.13970887428916365, -2.9579864247315813e-18, 0.15499674192394097, 9.585415594114324e-18, 0.1702119252854744, -3.541164079802125e-18,
    0.18534794999569476, 4.180692268843079e-18, 0.2003985538258785, 3.1399542871844493e-18, 0.21535769969773805, 4.738160130078733e-19,
    0.23021958727684372, 1.2313404529142703e-17, 0.24497866312686414, 1.0698755618734451e-17, 0.2596296294082575, 1.9238754924615304e-17,
    0.2741674511196588, 8.261353575163773e-18, 0.2885873618940774, -1.428369957377257e-17, 0.3028848683749714, -1.1010827903001369e-17,
    0.31705575320914703, -1.893928924292642e-17, 0.3310960767041321, -7.952610375793799e-18, 0.34500217720710513, -2.2938804755578304e-17,
    0.35877067027057225, -2.4623815582638635e-17, 0.3723984466767542, 1.9612311504845653e-17, 0.38588266939807375, 2.378822732491941e-17,
    0.39922076957525254, 2.246598105617042e-17, 0.4124104415973873, -1.587652227770689e-17, 0.42544963737004227, 2.3315530741892885e-17,
    0.43833655985795783, -2.494277030626541e-17, 0.4510696559885235, -2.2703795229420475e-17, 0.4636476090008061, 2.2698777452961687e-17,
    0.4760693303227612, 1.4654487332256713e-17, 0.48833395105640554, -1.1373236189329585e-17, 0.5004408131472942, -4.7181675085518756e-17,
    0.5123894603107377, -2.5462781472855804e-17, 0.5241796287829132, 5.520094119641666e-18, 0.5358112379604637, -4.0637956834825575e-18,
    0.5472843809874369, 4.923709671396255e-17, 0.5585993153435624, -5.4556305485916264e-18, 0.5697564534829784, 1.2255062085054184e-17,
    0.5807563535676704, -1.441464378193067e-17, 0.5915997103351114, 4.920495453686772e-17, 0.6022873461349642, 2.950430737228402e-17,
    0.6128202021652414, -3.1552061848586226e-17, 0.6231993299340659, 2.672403885140095e-17, 0.6334258829691446, -2.7290767436015276e-17,
    0.6435011087932844, 1.5834785051444286e-17, 0.6534263411807619, 3.5800634857340095e-17, 0.6632029927060933, -3.076054864429649e-17,
    0.6728325475937632, -1.899315009714705e-17, 0.6823165548747481, 6.943223671560008e-18, 0.6916566218531999, -8.117151192285796e-18,
    0.7008544078844502, -1.987626234335816e-17, 0.7099116184635249, -4.597166450584887e-17, 0.7188299996216245, -2.1478388444456983e-17,
    0.7276113326265107, 2.569325697391839e-18, 0.7362574289814281, 3.473937648299457e-17, 0.7447701257160751, 3.708315849135547e-17,
    0.7531512809621944, -2.4256934659182068e-17, 0.7614027698055784, 9.850030332752822e-18, 0.7695264804056583, -3.704991905602721e-17,
    0.7775243103733478, -2.6676490951944502e-17, 0.7853981633974483, 3.061616997868383e-17
];

// L'angle, de 0 à un quart de tour, de la direction (x + xl, y + yl) : deux nombres positifs, ni trop grands ni trop petits.
private method(double) angleOf(y: double, yl: double, x: double, xl: double) {
    let isSteep = y > x;
    let a = if (isSteep) x else y;
    let al = if (isSteep) xl else yl;
    let b = if (isSteep) y else x;
    let bl = if (isSteep) yl else xl;
    let i = round(a / b * 64.0);
    var t = 0.0;
    if (i == 0) { t = divideExact(a, al, b, bl); }
    else {                      // (a - c * b) / (b + c * a), où c est court
        let c = double(i) / 64.0;
        let p = timesExact(c, b);
        let pl = Engine.rest;
        let up = addExact(a, -p);
        let upl = Engine.rest - pl + al - c * bl;
        let q = timesExact(c, a);
        let ql = Engine.rest;
        let down = addExact(b, q);
        t = divideExact(up, upl, down, Engine.rest + ql + bl + c * al);
    }
    let tl = Engine.rest;
    let square = t * t;
    let sum = addExact(ARCS[2 * i], t);
    let rest = Engine.rest + tl + ARCS[2 * i + 1] - t * square * (1.0 / 3 - square * (0.2 - square * (1.0 / 7 - square / 9)));
    let angle = addExact(sum, rest);
    if (!isSteep) { return angle; }
    let left = Engine.rest;
    let other = addExact(1.5707963267948966, -angle);
    return addExact(other, Engine.rest + 6.123233995736766e-17 - left);
}

private method(double) atan2Real(y: double, x: double) {
    if (x != x || y != y) { return x + y; }
    let isBack = bitsOf(x) < 0;             // -0.0 compte aussi
    let isDown = bitsOf(y) < 0;
    var a = abs(y);
    var b = abs(x);
    var angle = 0.0;
    if (a > MAX_REAL || b > MAX_REAL) {     // sans limite : l'autre ne compte plus
        a = if (a > MAX_REAL) 1.0 else 0.0;
        b = if (b > MAX_REAL) 1.0 else 0.0;
    }
    if (a > 1e150 || b > 1e150) { a *= powerOfTwo(-560); b *= powerOfTwo(-560); }
    else if (a < 1e-150 && b < 1e-150) { a *= powerOfTwo(560); b *= powerOfTwo(560); }
    if (a < b * 1e-9 && !isBack) { angle = abs(y) / abs(x); Engine.rest = 0.0; }
    else if (a == 0.0 || a < b * 1e-40) { angle = 0.0; Engine.rest = 0.0; }
    else if (b < a * 1e-40) { angle = 1.5707963267948966; Engine.rest = 6.123233995736766e-17; }
    else { angle = angleOf(a, 0.0, b, 0.0); }
    if (isBack) {
        let left = Engine.rest;
        let other = addExact(3.141592653589793, -angle);
        angle = other + (Engine.rest + 1.2246467991473532e-16 - left);
    }
    return if (isDown) -angle else angle;
}
private method(double) atanReal(x: double) { return atan2Real(x, 1.0); }

// La racine de 1 - x * x, dont le reste va dans Engine.rest.
private method(double) otherSide(x: double) {
    let p = timesExact(x, x);
    let pl = Engine.rest;
    let square = addExact(1.0, -p);
    let low = Engine.rest - pl;
    if (square <= 0.0) { Engine.rest = 0.0; return 0.0; }
    let root = sqrt(square);
    let q = timesExact(root, root);
    return addExact(root, (square - q - Engine.rest + low) / (2.0 * root));
}

private method(double) asinReal(x: double) {
    let v = abs(x);
    if (!(v <= 1.0)) { return 0.0 / 0.0 * x; }
    if (v < 1e-8) { return x; }
    let side = otherSide(v);
    let angle = angleOf(v, 0.0, side, Engine.rest);
    return if (x < 0.0) -angle else angle;
}
private method(double) acosReal(x: double) {
    let v = abs(x);
    if (!(v <= 1.0)) { return 0.0 / 0.0 * x; }
    let side = otherSide(v);
    let angle = if (side == 0.0) 0.0 else angleOf(side, Engine.rest, v, 0.0);
    if (side == 0.0) { Engine.rest = 0.0; }
    if (x >= 0.0) { return angle; }
    let left = Engine.rest;
    let other = addExact(3.141592653589793, -angle);
    return other + (Engine.rest + 1.2246467991473532e-16 - left);
}

// --- Puissances et logarithmes ---

private let POWERS = [      // 2 puissance 0/64, 1/64... 63/64
    1.0, 0.0, 1.0108892860517005, -1.5234778603368577e-17, 1.0218971486541166, 5.109225028973444e-17, 1.0330248790212284,
    7.600838874027088e-18, 1.0442737824274138, 8.551889705537965e-17, 1.0556451783605572, 1.759325738772092e-18, 1.0671404006768237,
    -7.899853966841582e-17, 1.0787607977571199, -6.656660436056593e-17, 1.0905077326652577, -3.046782079812471e-17, 1.102382583307841,
    5.2660368715706944e-17, 1.1143867425958924, 1.0410278456845571e-16, 1.1265216186082418, 5.165856758795457e-17, 1.1387886347566916,
    8.912812676025408e-17, 1.1511892299529827, 3.250710218863827e-17, 1.1637248587775775, 3.8292048369240935e-17, 1.1763969916502812,
    5.554203254218079e-17, 1.189207115002721, 3.982015231465646e-17, 1.202156731452703, 6.644981499252301e-17, 1.215247359980469,
    -7.712630692681488e-17, 1.22848053610687, -1.89878163130253e-17, 1.241857812073484, 4.658027591836937e-17, 1.255380757024691,
    -6.7113898212968784e-18, 1.2690509571917332, 2.667932131342186e-18, 1.2828700160787783, 1.713594918243561e-17, 1.2968395546510096,
    2.5382502794888315e-17, 1.3109612115247644, -7.181536135519454e-17, 1.3252366431597413, -2.8587312100388614e-17, 1.339667524053303,
    8.927282594831732e-17, 1.3542555469368927, 7.70094837980299e-17, 1.3690024229745905, 9.593797919118849e-17, 1.383909881963832,
    -6.770511658794786e-17, 1.3989796725383112, -9.614213209051323e-17, 1.4142135623730951, -9.667293313452913e-17, 1.42961333839197,
    -1.2031642489053655e-17, 1.4451808069770467, -3.0237581349939873e-17, 1.460917794180647, -5.600377186075216e-17, 1.4768261459394993,
    -3.483994556892796e-17, 1.4929077282912648, 1.4192920154284036e-17, 1.5091644275934228, -1.016455327754295e-16, 1.5255981507445384,
    -1.1024941712342561e-16, 1.5422108254079407, 7.949834809697621e-17, 1.559004400237837, 3.7812070533575275e-17, 1.5759808451078865,
    -1.0136916471278304e-17, 1.593142151342267, -1.0094406542311964e-16, 1.6104903319492543, 2.4707192569797888e-17, 1.6280274218573478,
    -6.712955084707084e-17, 1.645755478153965, -1.0125679913674773e-16, 1.6636765803267364, 5.8909926967131e-17, 1.681792830507429,
    8.199010020581497e-17, 1.7001063537185235, -8.0237193703977e-18, 1.718619298122478, -1.851380418263111e-17, 1.7373338352737062,
    3.164389299292957e-17, 1.7562521603732995, 2.960140695448873e-17, 1.7753764925265212, 6.429731796556572e-17, 1.7947090750031072,
    1.8227458427912087e-17, 1.8142521755003989, -9.969531538920349e-17, 1.8340080864093424, 3.283107224245627e-17, 1.8539791250833855,
    9.761887490727594e-17, 1.8741676341103, -6.122763413004143e-17, 1.8945759815869656, 3.4034035352165297e-17, 1.9152065613971474,
    -1.0619946056195963e-16, 1.9360617934922943, 1.0332385960676326e-16, 1.9571441241754002, 8.960767791036668e-17, 1.978456026387951,
    4.0388753109278167e-17
];
private let LOGS = [        // pour 90/128, 91/128... : un nombre court proche de son inverse, puis l'opposé du logarithme de celui-ci
    1.421875, -0.3519764231571782, 1.2953893030191963e-17, 1.40625, -0.3409265869705932, -1.7467136443544747e-17, 1.390625,
    -0.329753286372468, -2.122020616196946e-18, 1.376953125, -0.31987317777276086, -4.226777461860662e-18, 1.361328125,
    -0.3084607857210161, -4.0879808229846266e-18, 1.34765625, -0.2983669725517973, 1.1440869858035824e-18, 1.333984375,
    -0.28817023453128227, -1.3116746400885017e-17, 1.3203125, -0.2778684510034563, 9.16018294909263e-19, 1.306640625,
    -0.26745943508872067, -2.016149769976068e-19, 1.29296875, -0.2569409308975004, -6.30788074376329e-18, 1.279296875,
    -0.24631061059574413, -1.4011576532971364e-19, 1.267578125, -0.23710809166458222, 5.717872604233848e-18, 1.255859375,
    -0.2278200991981116, 6.075458515600861e-18, 1.2421875, -0.21687393830061436, -4.551026193234283e-18, 1.23046875, -0.2073951943460706,
    6.623981508424082e-18, 1.21875, -0.19782574332991987, -1.2821194372980142e-17, 1.20703125, -0.188163832418183, 4.497983271338944e-18,
    1.1953125, -0.1784076574728183, 1.2432553788701131e-17, 1.185546875, -0.17020416601999047, -5.824871705125833e-18, 1.173828125,
    -0.1602703094956998, -8.056249348852825e-18, 1.1640625, -0.15191604202584197, -6.4838631244022194e-18, 1.15234375,
    -0.14179791186025734, -1.3587228662372945e-17, 1.142578125, -0.1332872221923487, -5.4138932268586174e-18, 1.1328125,
    -0.12470347850095724, 4.6522609636496624e-18, 1.123046875, -0.11604541575784265, -6.523568250648718e-18, 1.11328125,
    -0.10731173578908805, -4.480328406815626e-19, 1.103515625, -0.09850110610693316, 3.2823579183838276e-18, 1.09375,
    -0.08961215868968714, 5.4268129336647135e-18, 1.083984375, -0.08064348870692672, -8.3511763690095115e-19, 1.076171875,
    -0.0734101841134067, 1.583444187336235e-18, 1.06640625, -0.06429435070539725, -2.607864228825769e-18, 1.05859375,
    -0.056941376400138424, -4.849020418096643e-19, 1.048828125, -0.047673469469356904, 7.870678899236812e-19, 1.041015625,
    -0.04019679912633675, -3.2701228202402602e-18, 1.033203125, -0.032663806818791594, -3.2137479899873427e-18, 1.0234375,
    -0.02316705928153438, 1.1769544932063305e-18, 1.015625, -0.015504186535965254, 3.278321022892429e-19, 1.0078125,
    -0.007782140442054949, 1.2819179123343845e-20, 1.0, 0.0, 0.0, 0.9921875, 0.007843177461025893, 2.764708154124904e-19, 0.984375,
    0.015748356968139168, 1.0021578630528974e-18, 0.9765625, 0.023716526617316044, -1.5774243488668215e-18, 0.96875, 0.0317486983145803,
    3.0382263084680858e-18, 0.962890625, 0.03781545099681768, -1.4251832364060063e-19, 0.955078125, 0.045962135564635756,
    3.29282833444454e-18, 0.947265625, 0.054175734102024586, 1.6459865414896682e-18, 0.94140625, 0.06038051098890748,
    -2.1569637373409678e-18, 0.93359375, 0.06871389254805181, -2.5298812881248404e-18, 0.927734375, 0.07500982100486657,
    5.762099730680593e-18, 0.919921875, 0.08346653102309004, -4.417797553075552e-18, 0.9140625, 0.08985632912186105,
    -6.273760163689594e-19, 0.908203125, 0.09628721945215148, -3.4322603532248472e-18, 0.90234375, 0.10275973395776894,
    -4.707630866560681e-18, 0.89453125, 0.11145544092532282, 5.685957919022839e-18, 0.888671875, 0.11802720608855737,
    3.6022683425363865e-18, 0.8828125, 0.1246424452072766, -5.808912678940971e-18, 0.876953125, 0.1313017372972535,
    -9.789371668371751e-18, 0.87109375, 0.13800567301944372, -3.082753002960249e-18, 0.865234375, 0.14475485499437216,
    -9.638054543649367e-18, 0.859375, 0.15154989812720093, 5.1669593684615594e-18, 0.853515625, 0.15839142994391764,
    -4.805867816472488e-18, 0.84765625, 0.16528009093910292, -6.262313551919987e-19, 0.841796875, 0.17221653493576,
    -4.7047460454344384e-18, 0.8359375, 0.179201429457711, -1.0785017454858423e-17, 0.83203125, 0.18388527877013736,
    6.716094199344591e-18, 0.826171875, 0.1909524459932298, 1.2753558105240179e-17, 0.8203125, 0.1980699137620938, 3.742843482461439e-18,
    0.814453125, 0.20523840324070633, 6.493380582797194e-18, 0.810546875, 0.21004610480880948, 1.1583669345998444e-17, 0.8046875,
    0.2173012756899814, 1.6168452453763015e-18, 0.80078125, 0.2221674653411543, -1.0797202916767509e-17, 0.794921875, 0.2295114395969128,
    -1.2166730011885714e-17, 0.791015625, 0.23443755793296864, 6.9205002696776166e-18, 0.78515625, 0.24187253642048673,
    -3.5869293176775316e-18, 0.78125, 0.24686007793152578, 1.361743371748368e-17, 0.775390625, 0.2543883443523174, -1.428296341374898e-17,
    0.771484375, 0.2594388601383859, 8.775568434888777e-18, 0.765625, 0.26706278524904525, -7.32891532732017e-18, 0.76171875,
    0.27217788591581565, 1.9460544362807653e-17, 0.7578125, 0.27731928541623435, -7.44528405583513e-18, 0.75390625, 0.2824872555746769,
    1.3652325538490778e-17, 0.748046875, 0.2902896358588618, -1.055555326711204e-17, 0.744140625, 0.2955252499128068,
    3.2722484018602266e-19, 0.740234375, 0.30078841995708144, -6.252253064633693e-18, 0.736328125, 0.30607943759149703,
    -6.263554224803463e-18, 0.73046875, 0.31406882762497584, 7.311073985078525e-18, 0.7265625, 0.3194307707663612, 1.354256857264811e-18,
    0.72265625, 0.32482161940123766, -3.7162556628635935e-18, 0.71875, 0.33024168687057687, -1.0828321637483858e-17, 0.71484375,
    0.33569129163814154, -7.183773020381283e-18, 0.7109375, 0.34117075740276714, -1.9366790062602867e-17, 0.70703125, 0.3466804132137367,
    1.2904632283500345e-17, 0.703125, 0.3522205935893521, 5.7233316949182485e-18
];

// e puissance x + low.
private method(double) expOf(x: double, low: double) {
    if (x > 710.0) { return 1.0 / 0.0; }
    if (x < -746.0) { return 0.0; }
    let count = round(x * 92.33248261689366);
    let n = double(count);
    let first = x - n * 0.010830424695996044;                           // exact
    let t = addExact(first, -(n * 2.5310172166650877e-13));
    let tl = Engine.rest + low;
    let square = t * t;
    let more = tl + square * (0.5 + t * (1.0 / 6 + t * (1.0 / 24 + t * (1.0 / 120 + t / 720)))) + t * tl;
    let i = count & 63;
    let power = count >> 6;
    let base = POWERS[2 * i];
    let p = timesExact(base, t);
    let pl = Engine.rest;
    let sum = addExact(base, p);
    let rest = Engine.rest + pl + POWERS[2 * i + 1] * (1.0 + t) + base * more;
    if (power > 0) { return (sum + rest) * powerOfTwo(power - 1) * 2.0; }
    if (power > -1022 || power == -1022 && sum + rest >= 1.0) { return (sum + rest) * powerOfTwo(power); }
    // Un résultat minuscule garde moins de chiffres : il faut un seul arrondi, au bon endroit.
    let value = addExact(sum, rest);
    let left = Engine.rest;
    let big = powerOfTwo(-1022 - power);
    let whole = addExact(big, value);
    return (whole + (Engine.rest + left) - big) * powerOfTwo(power + 200) * powerOfTwo(-200);
}

// Le logarithme de x, positif, dont le reste va dans Engine.rest.
private method(double) logOf(x: double) {
    var bits = bitsOf(x);
    var power = -1023;
    if (bits >>> 52 == 0) { bits = bitsOf(x * powerOfTwo(60)); power -= 60; }
    power += bits >>> 52;
    var m = realOf(bits & (1 << 52) - 1 | 1023 << 52);      // de 1 à 2
    if (m > 1.4142) { m = m / 2.0; power++; }
    let i = (round(m * 128.0) - 90) * 3;
    let p = timesExact(m, LOGS[i]);
    let r = p - 1.0;                                    // exact
    let rl = Engine.rest;
    let square = timesExact(r, r);
    let squareLow = Engine.rest;
    let n = double(power);
    let start = addExact(n * 0.6931471805601177, LOGS[i + 1]);
    var low = Engine.rest;
    let next = addExact(start, r);
    low += Engine.rest;
    let sum = addExact(next, -0.5 * square);
    low += Engine.rest;
    let tail = r * square * (1.0 / 3 - r * (0.25 - r * (0.2 - r * (1.0 / 6 - r * (1.0 / 7 - r * (0.125 - r * (1.0 / 9 - r * 0.1)))))));
    let rest = low + (rl - rl * (r - square) - 0.5 * squareLow + LOGS[i + 2] + n * -1.7239444525614835e-13) + tail;
    return addExact(sum, rest);
}

private method(double) expReal(x: double) {
    if (x != x) { return x; }
    return if (abs(x) < 1e-17) 1.0 else expOf(x, 0.0);
}

private method(double) logReal(x: double) {
    if (x > 0.0) { return if (x > MAX_REAL) x else logOf(x); }
    return if (x == 0.0) -1.0 / 0.0 else if (x != x) x else 0.0 / 0.0;
}
private method(double) log10Real(x: double) {
    if (!(x > 0.0) || x > MAX_REAL) { return logReal(x); }
    let l = logOf(x);
    let low = Engine.rest;
    let p = timesExact(l, 0.4342944819032518);
    return p + (Engine.rest + l * 1.098319650216765e-17 + low * 0.4342944819032518);
}

private method(double) powerReal(x: double, y: double) {
    if (y == 0.0 || x == 1.0) { return 1.0; }
    if (x != x || y != y) { return x + y; }
    let v = abs(x);
    let size = abs(y);
    // Un nombre négatif n'a de puissance que si y est entier ; elle est négative si y est impair.
    let isWhole = size >= 9007199254740992.0 || double(int(y)) == y;
    let isOdd = size < 9007199254740992.0 && isWhole && (int(y) & 1) == 1;
    let isNegative = bitsOf(x) < 0 && isOdd;
    var result = 0.0;
    if (size > MAX_REAL) { result = if (v == 1.0) 1.0 else if (v > 1.0 == y > 0.0) 1.0 / 0.0 else 0.0; }
    else if (v == 0.0 || v > MAX_REAL) { result = if (v == 0.0 == y > 0.0) 0.0 else 1.0 / 0.0; }
    else if (x < 0.0 && !isWhole) { return 0.0 / 0.0; }
    else if (v == 1.0) { result = 1.0; }
    else {
        let l = logOf(v);
        let low = Engine.rest;
        let about = y * l;
        if (about > 710.0) { result = 1.0 / 0.0; }
        else if (about < -746.0) { result = 0.0; }
        else if (abs(about) < 1e-17) { result = 1.0; }
        else {
            let p = timesExact(y, l);
            result = expOf(p, Engine.rest + y * low);
        }
    }
    return if (isNegative) -result else result;
}
