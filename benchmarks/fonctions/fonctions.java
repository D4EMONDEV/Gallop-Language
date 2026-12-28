import java.util.stream.LongStream;

class Main {
    public static void main(String[] args) {
        long[] nombres = LongStream.rangeClosed(1, 1000000).toArray();
        long total = 0;
        for (int i = 1; i <= 20; i++) {
            long tour = i;
            total += LongStream.of(nombres).map(x -> x * tour % 1000).filter(x -> x % 3 == 0).map(x -> x + 1).sum();
        }
        System.out.println(total);
    }
}
