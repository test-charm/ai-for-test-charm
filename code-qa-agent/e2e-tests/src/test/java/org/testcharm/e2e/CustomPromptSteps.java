package org.testcharm.e2e;

import io.cucumber.java.zh_cn.当;
import io.cucumber.java.zh_cn.那么;

import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Map;
import java.util.concurrent.TimeUnit;

import static org.testcharm.dal.Assertions.expect;

public class CustomPromptSteps {

    private Map<String, Object> startupResult;

    @当("以无效的系统提示词路径启动 {string}")
    public void startWithInvalidPromptPath(String target) throws Exception {
        String command = "Chainlit".equals(target)
                ? "cd /tmp && python -c \"import sys; sys.path.insert(0, '/app'); import app\""
                : "cd /tmp && python -c \"import sys; sys.path.insert(0, '/app'); from mcp_server import create_mcp_server; create_mcp_server()\"";
        Path outputFile = Files.createTempFile("custom-prompt-check", ".log");
        ProcessBuilder pb = new ProcessBuilder(
                "docker", "compose", "--profile", "custom-prompt", "run", "--rm", "--no-deps",
                "-e", "CQA_SYSTEM_PROMPT_PATH=nonexistent/system_prompt.md",
                "code-qa-agent-custom-prompt",
                "sh", "-c", command);
        pb.redirectErrorStream(true);
        pb.redirectOutput(outputFile.toFile());
        Process process = pb.start();
        if (!process.waitFor(60, TimeUnit.SECONDS)) {
            process.destroyForcibly();
            throw new AssertionError("Startup check timed out");
        }
        startupResult = Map.of(
                "exitCode", process.exitValue(),
                "output", Files.readString(outputFile));
        Files.deleteIfExists(outputFile);
    }

    @那么("启动失败结果应满足:")
    public void 启动失败结果应满足(String dalExpression) {
        expect(startupResult).should(dalExpression);
    }
}
