package org.testcharm.extensions.dal;

import com.fasterxml.jackson.databind.ObjectMapper;
import lombok.SneakyThrows;
import org.testcharm.dal.DAL;
import org.testcharm.dal.runtime.Extension;

import java.io.ByteArrayOutputStream;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.util.Base64;
import java.util.List;
import java.util.Map;
import java.util.UUID;

public class OcrExtension implements Extension {

    @Override
    public void extend(DAL dal) {
        dal.getRuntimeContextBuilder().registerStaticMethodExtension(Methods.class);
    }

    public static class Methods {
        private static final String OCR_URL = "http://localhost:18884/tesseract";

        @SneakyThrows
        public static String ocr(String base64Image) {
            byte[] image = Base64.getDecoder().decode(base64Image.substring(base64Image.indexOf(',') + 1));
            return ocr(image);
        }

        @SneakyThrows
        public static String ocr(byte[] image) {
            String boundary = "----ocr-" + UUID.randomUUID();
            String options = new ObjectMapper().writeValueAsString(Map.of("languages", List.of("eng")));
            ByteArrayOutputStream body = new ByteArrayOutputStream();
            body.write(("--" + boundary + "\r\n").getBytes(StandardCharsets.UTF_8));
            body.write("Content-Disposition: form-data; name=\"options\"\r\n\r\n".getBytes(StandardCharsets.UTF_8));
            body.write(options.getBytes(StandardCharsets.UTF_8));
            body.write(("\r\n--" + boundary + "\r\n").getBytes(StandardCharsets.UTF_8));
            body.write("Content-Disposition: form-data; name=\"file\"; filename=\"image.png\"\r\n".getBytes(StandardCharsets.UTF_8));
            body.write("Content-Type: image/png\r\n\r\n".getBytes(StandardCharsets.UTF_8));
            body.write(image);
            body.write(("\r\n--" + boundary + "--\r\n").getBytes(StandardCharsets.UTF_8));

            HttpRequest request = HttpRequest.newBuilder(URI.create(OCR_URL))
                    .header("Content-Type", "multipart/form-data; boundary=" + boundary)
                    .header("Accept", "application/json")
                    .POST(HttpRequest.BodyPublishers.ofByteArray(body.toByteArray()))
                    .build();
            HttpResponse<String> response = HttpClient.newBuilder()
                    .version(HttpClient.Version.HTTP_1_1)
                    .build()
                    .send(request, HttpResponse.BodyHandlers.ofString());
            if (response.statusCode() != 200) {
                throw new AssertionError("OCR failed with status " + response.statusCode() + ": " + response.body());
            }
            return new ObjectMapper().readTree(response.body()).path("data").path("stdout").asText().trim();
        }
    }
}
