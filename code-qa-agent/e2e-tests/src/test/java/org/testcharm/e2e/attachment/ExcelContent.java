package org.testcharm.e2e.attachment;

import org.apache.poi.ss.usermodel.CellType;
import org.apache.poi.ss.util.CellReference;
import org.apache.poi.xssf.usermodel.XSSFRow;
import org.apache.poi.xssf.usermodel.XSSFSheet;
import org.apache.poi.xssf.usermodel.XSSFWorkbook;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.lang.reflect.Field;
import java.util.Date;
import java.util.List;
import java.util.Optional;

public class ExcelContent {

    private static final Date FIXED_DATE = new Date(1577836800000L);

    public static byte[] build(List<SheetContent> sheets, ExtraRows extraRows) {
        try (XSSFWorkbook workbook = new XSSFWorkbook();
             ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            workbook.getProperties().getCoreProperties().setCreated(Optional.of(FIXED_DATE));
            workbook.getProperties().getCoreProperties().setModified(Optional.of(FIXED_DATE));
            for (SheetContent sheetContent : sheets) {
                XSSFSheet sheet = workbook.createSheet(sheetContent.getName());
                List<ExcelRow> rows = sheetContent.getRows();
                for (int i = 0; i < rows.size(); i++) {
                    ExcelRow rowData = rows.get(i);
                    XSSFRow row = sheet.createRow(i);
                    if (rowData != null) {
                        for (Field field : ExcelRow.class.getDeclaredFields()) {
                            field.setAccessible(true);
                            Object value = field.get(rowData);
                            if (value == null || String.valueOf(value).isEmpty()) {
                                continue;
                            }
                            int cellIndex = CellReference.convertColStringToIndex(field.getName());
                            if (value instanceof Boolean b) {
                                row.createCell(cellIndex, CellType.BOOLEAN).setCellValue(b);
                            } else if (value instanceof Number n) {
                                row.createCell(cellIndex, CellType.NUMERIC).setCellValue(n.doubleValue());
                            } else {
                                row.createCell(cellIndex, CellType.STRING).setCellValue(String.valueOf(value));
                            }
                        }
                    }
                }
            }
            if (extraRows != null) {
                XSSFSheet sheet = workbook.getSheet(extraRows.getSheet());
                int startRow = sheet.getLastRowNum() + 1;
                int column = CellReference.convertColStringToIndex(extraRows.getColumn());
                for (int i = 0; i < extraRows.getCount(); i++) {
                    sheet.createRow(startRow + i).createCell(column).setCellValue(extraRows.getValue());
                }
            }
            workbook.write(out);
            return out.toByteArray();
        } catch (IOException | IllegalAccessException e) {
            throw new RuntimeException("Failed to generate Excel file", e);
        }
    }
}
