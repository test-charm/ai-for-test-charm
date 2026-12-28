package org.testcharm.e2e.attachment;

import lombok.Getter;
import lombok.Setter;

@Getter
@Setter
public class ExtraRows {
    private String sheet;
    private String column = "A";
    private String value;
    private int count;
}
