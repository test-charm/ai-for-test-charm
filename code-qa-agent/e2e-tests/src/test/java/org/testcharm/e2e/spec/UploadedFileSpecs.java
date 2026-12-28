package org.testcharm.e2e.spec;

import org.testcharm.e2e.attachment.ExtraRows;
import org.testcharm.e2e.attachment.ExcelRow;
import org.testcharm.e2e.attachment.PadEntries;
import org.testcharm.e2e.attachment.SheetContent;
import org.testcharm.e2e.attachment.UploadedFile;
import org.testcharm.e2e.attachment.UploadedFiles;
import org.testcharm.e2e.attachment.ZipEntryFile;
import org.testcharm.jfactory.Spec;

public class UploadedFileSpecs {

    public static class UploadedFilesSpec extends Spec<UploadedFiles> {
        @Override
        public void main() {
            property("attachments[]").apply("UploadedFileSpec");
        }
    }

    public static class UploadedFileSpec extends Spec<UploadedFile> {
        @Override
        public void main() {
            property("mime").defaultValue("application/zip");
            property("encoding").defaultValue("UTF-8");
            property("raw").defaultValue(null);
            property("entries[]").apply("ZipEntryFileSpec");
        }
    }

    public static class ZipEntryFileSpec extends Spec<ZipEntryFile> {
        @Override
        public void main() {
            property("directory").defaultValue(false);
            property("content").defaultValue(null);
            property("imageText").defaultValue(null);
            property("sheets[]").apply("SheetContentSpec");
        }
    }

    public static class PadEntriesSpec extends Spec<PadEntries> {
        @Override
        public void main() {
            property("prefix").defaultValue(null);
            property("suffix").defaultValue(null);
            property("count").defaultValue(0);
            property("text").defaultValue(null);
        }
    }

    public static class SheetContentSpec extends Spec<SheetContent> {
        @Override
        public void main() {
            property("rows[]").apply("ExcelRowSpec");
        }
    }

    public static class ExcelRowSpec extends Spec<ExcelRow> {
        @Override
        public void main() {
            property("A").defaultValue(null);
            property("B").defaultValue(null);
        }
    }

    public static class ExtraRowsSpec extends Spec<ExtraRows> {
        @Override
        public void main() {
            property("column").defaultValue("A");
            property("value").defaultValue(null);
            property("count").defaultValue(0);
        }
    }
}
