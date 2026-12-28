package org.testcharm.e2e.attachment;

import lombok.Getter;
import lombok.Setter;
import lombok.SneakyThrows;

import java.nio.charset.StandardCharsets;
import java.util.zip.ZipEntry;
import java.util.zip.ZipOutputStream;

@Getter
@Setter
public class PadEntries {
    private String prefix;
    private String suffix;
    private int count;
    private String text;

    @SneakyThrows
    public void writeTo(ZipOutputStream zip) {
        for (int i = 1; i <= count; i++) {
            zip.putNextEntry(new ZipEntry(prefix + String.format("%02d", i) + suffix));
            zip.write(text.getBytes(StandardCharsets.UTF_8));
            zip.closeEntry();
        }
    }
}
