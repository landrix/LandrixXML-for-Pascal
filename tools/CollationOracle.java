/* LandrixXml - dependency-free XML library for Delphi and Free Pascal.

   Copyright (c) 2026 Landrix Software
   Licensed under the MIT License. See the LICENSE file in the project root
   or https://opensource.org/licenses/MIT for the full license text.

   What the collators of java.text do, asked through their public
   interface (compare and CollationElementIterator; the rules themselves
   are not read). For tools/gen-collation.py; run in source file mode:

   java CollationOracle.java languages
     every language code of two or three letters whose collator does not
     order as the root one: "CODE GROUP" (codes with the same order have
     the same group, its first code)

   java CollationOracle.java elements LANGUAGE...
     per language ("" as "root") a line "L LANGUAGE", then "E TEXT :
     P.S.T ..." for every character of the BMP that has elements of its
     own and for every character sequence that is not the elements of its
     characters (TEXT in hex, the elements as primary, secondary and
     tertiary order); characters without a line are unmapped: a fixed
     first element and one with the UTF-16 code unit as the primary order

   java CollationOracle.java compare FILE
     FILE: lines "LANGUAGE HEX HEX" (the UTF-16 code units of two strings,
     four digits each); writes per line -1, 0 or 1 as compare() gives it
     and as the collation keys of the two strings do */

import java.math.BigInteger;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.security.MessageDigest;
import java.text.*;
import java.util.*;

public class CollationOracle {
    static final int UNMAPPED = 0x7FFF;

    static RuleBasedCollator collator(String language) {
        return (RuleBasedCollator) Collator.getInstance(
            language.equals("root") ? Locale.ROOT : Locale.of(language));
    }

    static int[] elements(CollationElementIterator it, String s) {
        it.setText(s);
        int[] r = new int[s.length() * 4 + 8];
        int n = 0, o;
        while ((o = it.next()) != CollationElementIterator.NULLORDER) {
            if (n == r.length)
                r = Arrays.copyOf(r, 2 * n);
            r[n++] = o;
        }
        return Arrays.copyOf(r, n);
    }

    static boolean unmapped(int[] e, int c) {
        return e.length == 2 && CollationElementIterator.primaryOrder(e[0]) == UNMAPPED && e[1] == c << 16;
    }

    static int[] join(int[] a, int[] b) {
        int[] r = Arrays.copyOf(a, a.length + b.length);
        System.arraycopy(b, 0, r, a.length, b.length);
        return r;
    }

    /** sequences are not looked for among the CJK characters, which only
        the collators of these languages map */
    static boolean sequenceCharacter(int cp) {
        return cp < 0x2E80 || cp >= 0xFB00;
    }

    /** every character and character sequence with elements of its own */
    static TreeMap<String, int[]> table(RuleBasedCollator c) {
        CollationElementIterator it = c.getCollationElementIterator("");
        TreeMap<String, int[]> t = new TreeMap<>();
        List<String> mapped = new ArrayList<>(), extend = new ArrayList<>();
        for (int cp = 0; cp < 0x10000; cp++) {
            if (cp >= 0xD800 && cp < 0xE000)
                continue;
            String s = String.valueOf((char) cp);
            int[] e = elements(it, s);
            if (unmapped(e, cp))
                continue;
            t.put(s, e);
            if (sequenceCharacter(cp))
                mapped.add(s);
            if (cp < 0x180 && Character.isLetter(cp) || cp >= 0x300 && cp < 0x370)
                extend.add(s);
        }
        List<String> found = new ArrayList<>();
        for (String x : mapped)
            for (String y : mapped) {
                String s = x + y;
                int[] e = elements(it, s);
                if (!Arrays.equals(e, join(t.get(x), t.get(y)))) {
                    t.put(s, e);
                    found.add(s);
                }
            }
        for (int i = 0; i < found.size(); i++)
            for (String z : extend) {
                String s = found.get(i) + z;
                int[] e = elements(it, s);
                if (!Arrays.equals(e, join(t.get(found.get(i)), t.get(z)))
                    /* not the first character and a sequence after it */
                    && !(t.containsKey(s.substring(1)) && s.length() == 3
                         && Arrays.equals(e, join(t.get(s.substring(0, 1)), t.get(s.substring(1)))))) {
                    t.put(s, e);
                    found.add(s);
                }
            }
        return t;
    }

    static void add(MessageDigest d, int[] e) {
        ByteBuffer b = ByteBuffer.allocate(4 * e.length + 4).putInt(e.length);
        for (int o : e)
            b.putInt(o);
        d.update(b.array());
    }

    /** a digest of the elements of every character and pair of characters
        and of the order of the accents (from the end, as in French) */
    static String behaviour(RuleBasedCollator c) throws Exception {
        CollationElementIterator it = c.getCollationElementIterator("");
        MessageDigest d = MessageDigest.getInstance("SHA-256");
        List<String> mapped = new ArrayList<>();
        for (int cp = 0; cp < 0x10000; cp++) {
            String s = String.valueOf((char) cp);
            int[] e = elements(it, s);
            add(d, e);
            if (!unmapped(e, cp) && sequenceCharacter(cp))
                mapped.add(s);
        }
        for (String x : mapped)
            for (String y : mapped)
                add(d, elements(it, x + y));
        add(d, new int[] {c.compare("cot\u00e9", "c\u00f4te"), c.getStrength(), c.getDecomposition()});
        return new BigInteger(1, d.digest()).toString(16);
    }

    static void languages() throws Exception {
        List<RuleBasedCollator> collators = new ArrayList<>();
        List<String> behaviours = new ArrayList<>(), codes = new ArrayList<>();
        String letters = "abcdefghijklmnopqrstuvwxyz";
        List<String> all = new ArrayList<>();
        all.add("root");
        for (char x : letters.toCharArray())
            for (char y : letters.toCharArray())
                all.add("" + x + y);
        for (char x : letters.toCharArray())
            for (char y : letters.toCharArray())
                for (char z : letters.toCharArray())
                    all.add("" + x + y + z);
        for (String code : all) {
            RuleBasedCollator c = collator(code);
            int i = collators.indexOf(c);
            if (i < 0) {
                String b = behaviour(c);
                i = behaviours.indexOf(b);
                collators.add(c);
                behaviours.add(b);
                codes.add(i < 0 ? code : codes.get(i));
                i = collators.size() - 1;
            }
            if (!codes.get(i).equals("root"))
                System.out.println(code + " " + codes.get(i));
        }
    }

    static void elements(String language) {
        System.out.println("L " + language);
        for (Map.Entry<String, int[]> e : table(collator(language)).entrySet()) {
            StringBuilder b = new StringBuilder("E");
            for (char c : e.getKey().toCharArray())
                b.append(String.format(" %04X", (int) c));
            b.append(" :");
            for (int o : e.getValue())
                b.append(' ').append(CollationElementIterator.primaryOrder(o)).append('.')
                    .append(CollationElementIterator.secondaryOrder(o)).append('.')
                    .append(CollationElementIterator.tertiaryOrder(o));
            System.out.println(b);
        }
    }

    static String text(String hex) {
        char[] c = new char[hex.length() / 4];
        for (int i = 0; i < c.length; i++)
            c[i] = (char) Integer.parseInt(hex.substring(4 * i, 4 * i + 4), 16);
        return new String(c);
    }

    static void compare(String file) throws Exception {
        Map<String, RuleBasedCollator> collators = new HashMap<>();
        StringBuilder b = new StringBuilder();
        for (String line : Files.readAllLines(Path.of(file), StandardCharsets.US_ASCII)) {
            String[] f = line.split(" ", -1);
            RuleBasedCollator c = collators.computeIfAbsent(f[0], CollationOracle::collator);
            String x = text(f[1]), y = text(f[2]);
            b.append(Integer.signum(c.compare(x, y))).append(' ')
                .append(Integer.signum(c.getCollationKey(x).compareTo(c.getCollationKey(y)))).append('\n');
        }
        System.out.print(b);
    }

    public static void main(String[] args) throws Exception {
        if (args[0].equals("languages"))
            languages();
        else if (args[0].equals("elements"))
            for (int i = 1; i < args.length; i++)
                elements(args[i]);
        else
            compare(args[1]);
    }
}
