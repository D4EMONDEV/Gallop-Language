import java.util.HashMap;

class Main {
    public static void main(String[] args) {
        var vus = new HashMap<Long, Long>();
        long x = 42;
        for (int i = 0; i < 5000000; i++) {
            x = x * 16807 % 2147483647;
            vus.merge(x % 1000003, 1L, Long::sum);
        }
        long total = 0;
        for (var e : vus.entrySet()) total += e.getKey() * e.getValue() % 7;
        System.out.println(vus.size() + " " + total);
    }
}
