#!/usr/bin/env bash
# Run in a clean checkout with BASIS_JAVA_DEPS pointing to local JDK 17 and API 35 compiler dependencies.
set -euo pipefail
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
jdk=$deps/jdk/Contents/Home
out=$(mktemp -d "$PWD/_build/typed-fields.XXXXXX")
export TMPDIR=$out
echo 'package lab.fluxion.basis; final class BuildConfig { static final int ROOT=3; }' > "$out/BuildConfig.java"
"$jdk/bin/javac" -Werror -cp "$deps/api35.jar" -d "$out" "$out/BuildConfig.java" platforms/android/app/src/main/java/lab/fluxion/basis/*.java
cat > "$out/Owners.java" <<'JAVA'
import java.util.*;
import java.lang.reflect.*;
class Owners {
    public static void main(String[] names) throws Exception {
        List<Class<?>> population = new ArrayList<>();
        for(String name:names) population.add(Class.forName(name, false, Owners.class.getClassLoader()));
        int pairs = 0;
        for (Class<?> c: population) {
            for (Field f: c.getDeclaredFields()) {
                if (Modifier.isStatic(f.getModifiers()) || !population.contains(f.getType())) continue;
                System.out.println(f.toString());
                if (c.getName().compareTo(f.getType().getName()) >= 0) continue;
                for (Field other: f.getType().getDeclaredFields()) {
                    if (Modifier.isStatic(other.getModifiers()) || other.getType() != c) continue;
                    ++pairs;
                    System.out.println("reciprocal fields: " + f + " <=> " + other);
                }
            }
        }
        System.out.println("main classes=" + names.length + " reciprocal strongly typed field pairs=" + pairs);
        if (pairs>0) System.exit(1);
    }
}
JAVA
"$jdk/bin/javac" -Werror -d "$out" "$out/Owners.java"
names=$(cd "$out" && find lab -name '*.class' | sed 's#/#.#g;s/.class$//')
"$jdk/bin/java" -cp "$out:$deps/api35.jar" Owners $names
