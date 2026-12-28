import java.nio.file.Files;
import java.nio.file.Path;

class Main {
    public static void main(String[] args) throws Exception {
        long total = 0, longs = 0;
        for (String ligne : Files.readAllLines(Path.of(args[0]))) {
            String[] bouts = ligne.split(";");
            total += Long.parseLong(bouts[1]);
            if (bouts[0].length() > 8) longs++;
        }
        System.out.println(total + " " + longs);
    }
}
