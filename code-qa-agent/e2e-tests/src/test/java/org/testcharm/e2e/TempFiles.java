package org.testcharm.e2e;

import lombok.SneakyThrows;
import org.springframework.stereotype.Component;

import java.nio.file.Files;
import java.nio.file.Path;
import java.util.stream.Stream;

@Component
public class TempFiles {

    public static final Path ROOT = Path.of("/tmp/code-qa-agent", "standalone");
    public static final Path UPLOAD_DATA = ROOT.resolve("uploads-data");

    public TempFiles() {
        ensureDirectories();
    }

    public Path getPath() {
        return ROOT;
    }

    @SneakyThrows
    public void clean() {
        ensureDirectories();
        try (Stream<Path> children = Files.list(ROOT)) {
            for (Path child : children.toList()) {
                if (!child.equals(UPLOAD_DATA)) {
                    deleteRecursively(child);
                }
            }
        }
        try (Stream<Path> children = Files.list(UPLOAD_DATA)) {
            for (Path child : children.toList()) {
                deleteRecursively(child);
            }
        }
    }

    @SneakyThrows
    private void ensureDirectories() {
        Files.createDirectories(UPLOAD_DATA);
    }

    @SneakyThrows
    private void deleteRecursively(Path path) {
        if (Files.isDirectory(path)) {
            try (Stream<Path> children = Files.list(path)) {
                for (Path child : children.toList()) {
                    deleteRecursively(child);
                }
            }
        }
        Files.deleteIfExists(path);
    }
}
