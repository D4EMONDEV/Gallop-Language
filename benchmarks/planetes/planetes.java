class Main {
    static class Astre {
        double x, y, z, vx, vy, vz, masse;

        Astre(double x, double y, double z, double vx, double vy, double vz, double masse) {
            this.x = x;
            this.y = y;
            this.z = z;
            this.vx = vx;
            this.vy = vy;
            this.vz = vz;
            this.masse = masse;
        }
    }

    static void avance(Astre[] astres, double dt) {
        for (int i = 0; i < astres.length; i++) {
            Astre a = astres[i];
            for (int j = i + 1; j < astres.length; j++) {
                Astre b = astres[j];
                double dx = a.x - b.x, dy = a.y - b.y, dz = a.z - b.z;
                double d2 = dx * dx + dy * dy + dz * dz;
                double force = dt / (d2 * Math.sqrt(d2));
                a.vx -= dx * b.masse * force;
                a.vy -= dy * b.masse * force;
                a.vz -= dz * b.masse * force;
                b.vx += dx * a.masse * force;
                b.vy += dy * a.masse * force;
                b.vz += dz * a.masse * force;
            }
        }
        for (Astre a : astres) {
            a.x += dt * a.vx;
            a.y += dt * a.vy;
            a.z += dt * a.vz;
        }
    }

    public static void main(String[] args) {
        Astre[] astres = {
            new Astre(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 39.47841760435743),
            new Astre(4.841431442464721, -1.1603200440274284, -0.10362204447112311, 0.606326392995832, 2.81198684491626, -0.02521836165988763, 0.03769367487038949),
            new Astre(8.34336671824458, 4.124798564124305, -0.4035234171143214, -1.0107743461787924, 1.8256623712304119, 0.008415761376584154, 0.011286326131968767),
            new Astre(12.894369562139131, -15.111151401698631, -0.22330757889265573, 1.0827910064415354, 0.8687130181696082, -0.010832637401363636, 0.0017237240570597112),
            new Astre(15.379697114850917, -25.919314609987964, 0.17925877295037118, 0.979090732243898, 0.5946989986476762, -0.034755955504078104, 0.0020336868699246304)
        };
        for (int i = 0; i < 2000000; i++) avance(astres, 0.01);
        System.out.println(Math.round((astres[0].x + astres[1].y + astres[2].z) * 1000000));
    }
}
