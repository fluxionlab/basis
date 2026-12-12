// Discover JUnit methods from the AGP javac output without loading Android classes.
import java.nio.file.*;
import jdk.internal.org.objectweb.asm.*;
import jdk.internal.org.objectweb.asm.tree.*;

class AndroidTests {
    public static void main(String[] args) throws Exception {
        try (var files = Files.walk(Path.of(args[0]))) {
            for (Path file : files.filter(p -> p.toString().endsWith(".class")).sorted().toList()) {
                ClassNode type = new ClassNode();
                new ClassReader(Files.readAllBytes(file)).accept(type, ClassReader.SKIP_CODE);
                for (MethodNode method : type.methods) {
                    if (method.visibleAnnotations == null) continue;
                    for (AnnotationNode annotation : method.visibleAnnotations) {
                        if (!annotation.desc.equals("Lorg/junit/Test;")) continue;
                        if (!method.desc.equals("()V") || (method.access & (Opcodes.ACC_PUBLIC |
                                Opcodes.ACC_STATIC | Opcodes.ACC_ABSTRACT)) != Opcodes.ACC_PUBLIC)
                            throw new IllegalArgumentException("Unknown JUnit method " + type.name + "." + method.name);
                        System.out.println(type.name.replace('/', '.') + " " + method.name);
                    }
                }
            }
        }
    }
}
