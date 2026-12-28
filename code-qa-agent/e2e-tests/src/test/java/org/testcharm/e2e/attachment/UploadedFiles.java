package org.testcharm.e2e.attachment;

import lombok.Getter;
import lombok.Setter;

import java.util.ArrayList;
import java.util.List;

@Getter
@Setter
public class UploadedFiles {
    private List<UploadedFile> attachments = new ArrayList<>();
}
