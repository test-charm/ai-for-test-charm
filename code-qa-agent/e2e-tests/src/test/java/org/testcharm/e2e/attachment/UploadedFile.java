package org.testcharm.e2e.attachment;

import lombok.Getter;
import lombok.Setter;
import lombok.SneakyThrows;
import org.testcharm.io.VirtualFile;

import java.io.ByteArrayOutputStream;
import java.nio.charset.Charset;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.zip.ZipOutputStream;

@Getter
@Setter
public class UploadedFile implements VirtualFile {
    private String name;
    private String mime;
    private String encoding = "UTF-8";
    private String raw;
    private List<ZipEntryFile> entries = new ArrayList<>();
    private PadEntries padEntries;

    @Override
    public String getName() {
        return name;
    }

    public String getMime() {
        return mime;
    }

    @Override
    @SneakyThrows
    public byte[] binary() {
        if (raw != null) {
            return raw.getBytes(StandardCharsets.UTF_8);
        }
        try (var output = new ByteArrayOutputStream();
             var zip = new ZipOutputStream(output, Charset.forName(encoding))) {
            for (ZipEntryFile entry : entries) {
                ZipEntryFile.writeTo(zip, entry);
            }
            if (padEntries != null) {
                padEntries.writeTo(zip);
            }
            zip.finish();
            return output.toByteArray();
        }
    }
}
