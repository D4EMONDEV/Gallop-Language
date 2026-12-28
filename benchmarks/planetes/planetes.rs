struct Astre {
    x: f64,
    y: f64,
    z: f64,
    vx: f64,
    vy: f64,
    vz: f64,
    masse: f64,
}

fn avance(astres: &mut Vec<Astre>, dt: f64) {
    for i in 0..astres.len() {
        let (avant, apres) = astres.split_at_mut(i + 1);
        let a = &mut avant[i];
        for b in apres.iter_mut() {
            let dx = a.x - b.x;
            let dy = a.y - b.y;
            let dz = a.z - b.z;
            let d2 = dx * dx + dy * dy + dz * dz;
            let force = dt / (d2 * d2.sqrt());
            a.vx -= dx * b.masse * force;
            a.vy -= dy * b.masse * force;
            a.vz -= dz * b.masse * force;
            b.vx += dx * a.masse * force;
            b.vy += dy * a.masse * force;
            b.vz += dz * a.masse * force;
        }
    }
    for a in astres.iter_mut() {
        a.x += dt * a.vx;
        a.y += dt * a.vy;
        a.z += dt * a.vz;
    }
}

fn main() {
    let mut astres = vec![
        Astre { x: 0.0, y: 0.0, z: 0.0, vx: 0.0, vy: 0.0, vz: 0.0, masse: 39.47841760435743 },
        Astre { x: 4.841431442464721, y: -1.1603200440274284, z: -0.10362204447112311, vx: 0.606326392995832, vy: 2.81198684491626, vz: -0.02521836165988763, masse: 0.03769367487038949 },
        Astre { x: 8.34336671824458, y: 4.124798564124305, z: -0.4035234171143214, vx: -1.0107743461787924, vy: 1.8256623712304119, vz: 0.008415761376584154, masse: 0.011286326131968767 },
        Astre { x: 12.894369562139131, y: -15.111151401698631, z: -0.22330757889265573, vx: 1.0827910064415354, vy: 0.8687130181696082, vz: -0.010832637401363636, masse: 0.0017237240570597112 },
        Astre { x: 15.379697114850917, y: -25.919314609987964, z: 0.17925877295037118, vx: 0.979090732243898, vy: 0.5946989986476762, vz: -0.034755955504078104, masse: 0.0020336868699246304 }
    ];
    for _ in 0..2000000 { avance(&mut astres, 0.01); }
    println!("{}", ((astres[0].x + astres[1].y + astres[2].z) * 1000000.0).round() as i64);
}
