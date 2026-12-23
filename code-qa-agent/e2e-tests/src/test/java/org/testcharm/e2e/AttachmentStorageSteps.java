package org.testcharm.e2e;

import io.cucumber.java.zh_cn.并且;
import org.springframework.beans.factory.annotation.Autowired;

import static org.testcharm.dal.Assertions.expect;

public class AttachmentStorageSteps {

    @Autowired
    private TempFiles tempFiles;

    @并且("图片附件应已持久化并满足:")
    public void 图片附件应已持久化并满足(String dalExpression) {
        expect(tempFiles.getPath().resolve("uploads-data")).should(dalExpression);
    }
}
