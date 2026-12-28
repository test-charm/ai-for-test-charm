package org.testcharm.e2e.attachment;

import lombok.Getter;
import lombok.Setter;
import lombok.SneakyThrows;
import org.testcharm.e2e.ImageProducer;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.zip.ZipEntry;
import java.util.zip.ZipOutputStream;

@Getter
@Setter
public class ZipEntryFile {
    private String name;
    private boolean directory;
    private String content;
    private String imageText;
    private List<SheetContent> sheets = new ArrayList<>();
    private ExtraRows extraRows;
    private List<String> lines = new ArrayList<>();

    @SneakyThrows
    public static void writeTo(ZipOutputStream zip, ZipEntryFile entry) {
        zip.putNextEntry(new ZipEntry(entry.name));
        if (!entry.directory) {
            zip.write(entry.toBytes());
        }
        zip.closeEntry();
    }

    private byte[] toBytes() throws IOException {
        if (imageText != null) {
            return ImageProducer.createImageWithText(imageText);
        }
        if (!sheets.isEmpty()) {
            return ExcelContent.build(sheets, extraRows);
        }
        if (!lines.isEmpty()) {
            return PdfContent.build(lines);
        }
        return content.getBytes(StandardCharsets.UTF_8);
    }
}
