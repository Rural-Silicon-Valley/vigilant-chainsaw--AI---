@echo off
REM ============================================================================
REM AI 文章聚合分析平台 - 每日自动任务脚本
REM
REM 功能:
REM   1. 运行所有已注册的爬虫，抓取最新文章。
REM   2. 将抓取到的数据导入数据库，并生成向量索引。
REM
REM 使用方法:
REM   - 直接双击运行此 .bat 文件。
REM   - 或在 Windows 任务计划程序中设置，实现每日自动执行。
REM
REM 注意:
REM   - 请确保此脚本位于项目根目录 (与 backend 文件夹同级)。
REM   - 运行前，请确保你的 Python 环境已激活，或 python 命令在系统路径中。
REM   - CRAWLER_LIMIT: 控制每个爬虫抓取的文章数量。
REM ============================================================================

ECHO [1/3] 设置环境变量...
SET CRAWLER_LIMIT=15
SET CRAWLED_DIR=backend/data/crawled
SET PROJECT_ROOT=%~dp0

REM 确保 python 命令可用
python --version >nul 2>&1
IF %ERRORLEVEL% NEQ 0 (
    ECHO 错误: 未找到 'python' 命令。请检查你的系统 PATH 或激活虚拟环境。
    PAUSE
    EXIT /B 1
)

ECHO [2/3] 开始运行所有爬虫 (每个最多 %CRAWLER_LIMIT% 篇)...
python backend/scripts/run_crawler.py --name all --limit %CRAWLER_LIMIT%

ECHO [3/3] 开始导入新数据并建立索引...
python backend/scripts/import_local.py --dir %CRAWLED_DIR% --embed --reindex

ECHO.
ECHO =================================
ECHO      所有任务已成功完成！
ECHO =================================
ECHO.
PAUSE
