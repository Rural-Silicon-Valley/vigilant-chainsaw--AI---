# AI 驱动型文章聚合分析平台 (后端 Phase 1 进行中)

## 已实现
- FastAPI 应用骨架与基础路由
- 数据模型: Article / Topic / ArticleTopic (+ auto_tags 自动标签字段)
- 向量模型表 ArticleVector（存储嵌入向量原型，支持可选 pgvector 双写）
- API: /articles, /article/{id}, /articles/by-date, /topics
- RSS 爬虫 (示例源: Hacker News RSS) `crawler/rss.py`
- 文章去重持久化服务 `services/persistence.py`
- 可选 HuggingFace 摘要（失败回退回截断） `services/ai_processing.py`
- 自动分类（关键词 + 可选 zero-shot 占位）：`services/classifier.py`；在 `process_articles_job` 中填充 `Article.auto_tags`
- Celery 任务：`crawl_job` / `process_articles_job` / `search_discover_job` / `retry_discovery_errors_job`
- 关键词搜索发现：Bing News API -> HTML 抓取 -> `trafilatura` 抽取 -> 摘要 / 分类 / 向量
- 语义搜索 `/search/semantic` 与相关文章 `/articles/{id}/related`
- SimHash 去重（精确 + 近似阈值）与 DiscoveryError 重试 + 指数退避
- 简易 Web 浏览页 `/web`（搜索 / 标签 / 分页）

## 运行步骤 (开发环境)

```powershell
cd backend
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt

# 启动 FastAPI
uvicorn main:app --reload --port 8000

# 单次执行任务（可在另一个终端）
celery -A app.tasks.celery_app.celery_app worker -l info
# 启动 beat 以调度发现/抓取/处理（需再开一个终端）
celery -A app.tasks.celery_app.celery_app beat -l info
# 也可手动调用：
python -c "from app.tasks.celery_app import crawl_job; print(crawl_job.delay())"
```

## 测试

```powershell
cd backend
pytest -q
```

## Docker 本地运行

```powershell
docker compose up --build
```
访问 API: <http://localhost:8000>  前端若需容器化可后续添加。

### 使用 PostgreSQL 与 Alembic 迁移
容器已包含 `postgres` 服务（账号/密码: `postgres` / `postgres`，数据库 `aggregator`）。

首次启动后执行迁移：
```powershell
cd backend
alembic upgrade head
```

生成新迁移（修改模型后）：
```powershell
alembic revision -m "add new field" --autogenerate
alembic upgrade head
```

如需在本地非容器环境使用 Postgres：在 `.env` 或环境变量设置：
```env
DATABASE_URL=postgresql+psycopg2://user:pass@localhost:5432/aggregator
```

## 前端开发 (Phase 2 初步界面)
目录: `frontend`

### 启动

```powershell
cd frontend
npm install
npm run dev
```
浏览器访问: <http://localhost:5173>  （通过代理调用后端 <http://localhost:8000>）

### 功能

- 首页：文章列表 / 排序（最新/最热门） / 日期过滤 / 添加主题
- 详情页：标题、元数据、摘要展示
- 样式：基础响应式栅格、卡片布局

### 结构概览

```text
frontend/
  src/
    api/client.ts      # API 调用封装
    pages/HomePage.tsx # 主页文章流
    pages/ArticlePage.tsx
    style.css          # 基础样式
    main.tsx           # 入口+路由
```

## 定时调度（示例思路）
开发阶段可用系统计划任务或 Celery Beat：
```bash
celery -A app.tasks.celery_app.celery_app beat -l info
```
（后续可在 beat 调度中添加每小时执行 `crawl_job` 与 `process_articles_job`）

## 下一步

- 扩展更多 RSS/网页源
- 引入更强的零样本 / 多标签分类模型（替换占位 pipeline）
- 引入真正的社交热度数据或自定义打分公式
- 前端展示自动标签过滤 / 标签云
- 更完善的测试覆盖（分类召回率、任务链路）
- （已开启）Web 关键词搜索发现 + 正文抽取 + 向量嵌入完善：增加去重、错误日志、标题提取
- 语义相似搜索 / 相关文章推荐接口
- SimHash / MinHash 内容近似去重
- ArXiv / 其它开放数据源接入（可选）
- pgvector / FAISS 等高效向量索引替换当前字符串存储

## 自动分类说明

`Article.auto_tags` 通过 `process_articles_job` 在生成摘要时同步填充：

1. 关键词匹配：`services/classifier.py` 中 `KEYWORD_TAGS` 字典维护标签 -> 关键词列表。
2. （可选）若安装 `transformers` 且未设置 `DISABLE_HF=1`，尝试 zero-shot multi-label（当前为直接构建 pipeline 占位，生产建议惰性加载并限制并发）。
3. 得分 >= 0.4 的标签纳入结果并去重，最终取前 10 个写入，以英文逗号分隔。

禁用 HuggingFace (加速本地/CI)：

```powershell
set DISABLE_HF=1  # CMD
$env:DISABLE_HF='1' # PowerShell
```

调整关键词：直接编辑 `services/classifier.py` 中 `KEYWORD_TAGS`。

后续可升级：

- 引入专门中文多标签模型（如 Bart/Roberta 多标签）
- 增加标签权重与置信度存储（新建关联表）
- 向量化 + 相似度聚类形成动态主题。

## 标签过滤说明

前端 `HomePage` 在获取文章后：
1. 解析每篇 `auto_tags` 字符串分割为数组；
2. 聚合去重形成标签集合（当前限制前 50 项以控 UI 复杂度）；
3. 用户点击某标签后仅显示包含该标签的文章，再次点击或“清除标签”恢复；
4. 标签与主题过滤、日期过滤可组合（标签过滤在客户端执行）。

后续可改进：
- 后端提供 `/articles?tag=XX` 服务器端筛选（支持分页、统计）。
- 增加标签热度（出现次数）排序显示。

当前实现补充：后端已提供 `?tag=` 参数，但出于跨 SQLite / Postgres 兼容与快速交付考虑，暂采用应用层（取批量后在内存中过滤）方式，数据量小阶段不会成为性能瓶颈，后期如需扩展可迁移为：

- 独立 `article_tags` 关联表（1:N），加索引；或
- Postgres `text[]` / GIN 索引实现高效包含查询。

因此目前 README 不再单独强调数据库端实现的必要性。

## 时区与时间戳

已引入 `app/utils/time.py`，统一使用 `now_utc()` 返回带 `UTC` 的 aware datetime；
模型 `Article.published_at/created_at`、`Topic.created_at` 迁移到带时区 `TIMESTAMP(timezone=True)`（Postgres）。

执行升级（含 0003 迁移）：

```powershell
cd backend
alembic upgrade head
```

注意：SQLite 测试环境不强制变更类型；Postgres 才生效。

## 附加优化（制作书外增强）

| 类别 | 项目 | 说明 |
| ---- | ---- | ---- |
| 时间处理 | Aware UTC 时间 | 统一使用 `now_utc()` 避免弃用 `utcnow()` 警告及时区歧义 |
| 模型加载 | 懒加载 HF 摘要/分类 | 仅在首次需要时初始化，测试与 CI 通过 `DISABLE_HF=1` 跳过 |
| 自动标签 | 客户端标签过滤 | 无额外后端查询压力，快速验证 UX 价值 |
| 测试稳定性 | 测试数据库重建策略 | 解决列新增后旧文件锁与结构失配问题 |

若需纳入正式制作书，可将本节拆分至“工程质量提升”阶段。

## 关键词搜索发现与向量嵌入说明

### 流程概述
`search_discover_job`（Celery Beat 每 60 分钟调度）按环境变量提供的关键词列表：
1. `Bing News API` 搜索最新新闻 URL 列表（`services/discovery.py`）。
2. 对每个 URL 使用 `httpx` 下载 HTML，过滤非 200 / 非 text/html。
3. 使用 `trafilatura` 抽取正文（`services/extraction.py`）。
4. 丢弃过短正文（默认 < 300 字符）。
5. 持久化 `Article(source='search')`；生成摘要/自动标签。
6. 使用 `sentence-transformers` 模型生成嵌入并写入 `ArticleVector`（当前以逗号拼接 string 原型存储，后续可迁移 pgvector）。

### 环境变量
| 变量 | 说明 | 示例/默认 |
| ---- | ---- | ---- |
| `BING_API_KEY` | Bing News 搜索 API Key，留空则搜索返回空列表 | （必填以启用真实发现） |
| `DISCOVERY_KEYWORDS` | 逗号分隔关键词列表 | `AI,大模型,数据安全,比特币` |
| `EMBEDDING_MODEL` | sentence-transformers 模型名 | `sentence-transformers/all-MiniLM-L6-v2` |
| `DISABLE_HF` | 测试/CI 禁用 HF 摘要加载 | `1` |

在 Windows PowerShell 设置示例：
```powershell
$env:BING_API_KEY="<your_key>"
$env:DISCOVERY_KEYWORDS="AI,大模型,人工智能,芯片"
$env:EMBEDDING_MODEL="sentence-transformers/all-MiniLM-L6-v2"
```

### 初始数据表（新增）
`ArticleVector`：
| 字段 | 类型 | 描述 |
| ---- | ---- | ---- |
| id | int | 主键 |
| article_id | FK -> Article.id | 关联文章 |
| model | str | 嵌入模型名 |
| dim | int | 向量维度 |
| vector | text | 逗号分隔浮点字符串（原型） |

### 后续规划
- 向量检索 API：`/articles/related?id=<id>` 基于内积/余弦（加载内存或 pgvector）。
- 去重：在插入前对正文做 SimHash，设阈值跳过近似重复。
- 更丰富标题：尝试 `<title>`、`og:title`、正文首句回退，不再使用 URL 截断。
- Map-Reduce 摘要：正文 > N 字时分段摘要再聚合。

### 测试策略
当前已添加 `tests/test_discovery_pipeline.py` 通过 monkeypatch：
- 假定固定搜索结果 URL
- Mock HTTP / 抽取 / 嵌入
- 验证文章与向量记录写入及摘要/标签生成

在未设置 `BING_API_KEY` 时任务安全地返回 0 条（避免 CI 网络调用）。

## 相似文章与语义检索（已实现）
 
### 组件

- `ArticleVector`：存储文章内容嵌入（逗号分隔 float）。
- 启动时 (`startup` 事件) 读取前 5000 条向量构建内存索引（`services/vector_index.py`）。
- 索引实现：默认纯 Python 余弦；可选安装 `faiss-cpu` 后在重建时切换（后续可加环境变量开关）。

### API

| 路径 | 方法 | 描述 |
| ---- | ---- | ---- |
| `/articles/{id}/related?top_k=5` | GET | 返回与指定文章最相近的文章（过滤自身） |
| `/admin/reindex-vectors` | POST | 手动重建内存索引（开发调试用途） |
| `/search/semantic?q=...` | GET | 输入查询字符串 -> 生成嵌入 -> 语义检索返回相似文章 |

### 使用

1. 运行发现/抓取生成带向量文章（`search_discover_job` 或 `retry_discovery_errors_job` 也会写入）。
2. 可执行重建：`POST /admin/reindex-vectors`（重新加载 ArticleVector / ArticleVectorPG）。
3. 相关文章：`/articles/{id}/related?top_k=5`。
4. 语义搜索：`/search/semantic?q=多模态大模型` 返回与查询嵌入最近的文章列表（默认 top_k=5，可加参数）。

### 未来增强

- FAISS / pgvector 高级索引（如 IVF / HNSW）。
- 相似度阈值过滤与多字段（标题 + 正文）加权。
- 命中结果基于时间/权重排序二次重排。

## 发现错误日志与自动重试

表：`DiscoveryError`（Migration 0005）

| 字段 | 描述 |
| ---- | ---- |
| url | 失败的目标 URL |
| reason | 截断的异常信息（<=400 字符） |
| created_at | 记录时间 |

触发：`search_discover_job` 抓取 / 抽取 / 向量化任意环节抛异常时记录，并继续后续 URL。

### 重试与退避

新增列（Migration 0009）：

| 列 | 描述 |
| --- | --- |
| attempts | 已尝试次数（Migration 0008）|
| last_attempted_at | 上一次尝试时间 |
| next_retry_at | 下次可重试时间（指数退避计算） |

任务：`retry_discovery_errors_job`（默认 beat 每 120 分钟）。逻辑：
1. 选择 `attempts < max_attempts` 且 `next_retry_at` 为空或已到期的错误。
2. 重试抓取 -> 抽取 -> 指纹去重 -> 摘要 / 标签 -> 嵌入。
3. 成功即删除错误记录；失败更新 `reason`。
4. 计算 `next_retry_at = now + base_delay * 2^(attempts-1)`（默认 base_delay=30 分钟）。

环境变量：

| 变量 | 默认 | 说明 |
| ---- | ---- | ---- |
| `SIMHASH_MAX_DISTANCE` | 0 | 近似去重 Hamming 距离阈值（0 == 仅精确哈希匹配） |
| `USE_PGVECTOR` | 0 | 为 1 时启用 pgvector 表写入 |

可手动触发：
```powershell
python -c "from app.tasks.celery_app import retry_discovery_errors_job;print(retry_discovery_errors_job())"
```

### 近似 SimHash 去重

默认只做：
1. URL 唯一约束
2. 指纹（128bit SimHash）精确匹配跳过

开启近似（`SIMHASH_MAX_DISTANCE>0`）后：
- 重试任务对最近 500 条有指纹文章执行 Hamming 距离比较；距离 <= 阈值视为重复。
- 建议阈值：内容极高相似 3–5；更宽松 8–10（可能引入误杀）。

性能考量：
- 500 * 128bit 位运算在 Python 下极轻量（毫秒级）。
- 后续数据量增大可：
  - 预切分 4×32bit 分桶（多段索引）
  - 或使用 LSH / BK-tree 结构进一步降耗。

### pgvector 可选存储
启用：
1. 确认数据库已安装扩展：`CREATE EXTENSION IF NOT EXISTS vector;`
2. 设置环境：`$env:USE_PGVECTOR='1'`
3. 运行迁移：`alembic upgrade head`
4. 后续嵌入将双写：`article_vectors`（字符串）与 `article_vectors_pg`（真正向量列）。

> 双写策略便于随时回退到纯字符串模式，也支持未来只保留 pgvector 并删除字符串列。

### 新增 /search/semantic 行为
请求：`/search/semantic?q=生成式AI&top_k=8`
流程：
1. 对查询做嵌入（同文章模型）。
2. 与内存向量索引（或 pgvector 查询）做余弦近似。
3. 返回 top_k 文章（包含相似度分数字段，如已实现）。

> 若模型尚未加载或无向量数据，会返回空数组（测试对该情况做兼容）。

### 环境变量总览（补充）

| 变量 | 用途 |
| ---- | ---- |
| `BING_API_KEY` | 启用 Bing News 关键词发现 |
| `DISCOVERY_KEYWORDS` | 发现关键词列表 |
| `EMBEDDING_MODEL` | sentence-transformers 模型名 |
| `DISABLE_HF` | 禁用 HuggingFace 摘要/分类加载 |
| `USE_PGVECTOR` | pgvector 双写开关 |
| `SIMHASH_MAX_DISTANCE` | 近似内容去重阈值 |
| `CELERY_BROKER_URL` / `CELERY_RESULT_BACKEND` | 覆盖默认 redis 地址（如需要） |

## 测试新增建议

新增/已覆盖测试场景：
1. 发现管线：向量写入与摘要/标签生成。
2. 语义搜索：查询嵌入 + 返回结构。
3. 相关文章：内存索引余弦近邻。
4. 重试任务：
   - 成功 -> 删除错误
   - 失败 -> attempts 递增，设置 next_retry_at
   - 近似指纹重复 -> 保留记录 attempts+1 不写文章。

可运行：
```powershell
cd backend
pytest -q
```

## Web 简易文章浏览页面 (/web)

已提供无需前端构建的基础 HTML：

| 路径 | 描述 |
| ---- | ---- |
| `/web` | 文章列表（支持 `?q=关键词` 标题/摘要模糊，`?tag=标签` 过滤） |
| `/web/{id}` | 文章详情页 |

示例：
```
http://127.0.0.1:8000/web
http://127.0.0.1:8000/web?q=AI
http://127.0.0.1:8000/web?tag=大模型
http://127.0.0.1:8000/web/12
```

> 若数据库为空，可先用下面的脚本快速生成演示数据。

## 新增脚本

位置：`backend/scripts/`

1. 启动脚本：`start_backend.ps1`
   - 参数：`-Install`（首次安装依赖），`-Port <端口>`
   - 使用：
     ```powershell
     cd backend\scripts
     ./start_backend.ps1 -Install -Port 8000
     ```
2. 演示数据：`seed_demo.py`
   - 生成若干 `source=demo` 的文章记录：
     ```powershell
     cd backend
     python scripts/seed_demo.py
     ```

生成后访问：`http://127.0.0.1:8000/web` 即可浏览。

## 常见快速操作清单

```powershell
# 启动后端（首次包含安装）
cd backend/scripts
./start_backend.ps1 -Install

# 或使用批处理脚本 (Windows CMD)
cd backend\scripts
start_backend.bat -install -port 8000

# 追加一些演示文章
cd ../
python scripts/seed_demo.py

# 手动触发关键词发现（需要 Bing Key）
$env:BING_API_KEY='你的key'
python -c "from app.tasks.celery_app import search_discover_job;print(search_discover_job())"

# 语义搜索查询
curl "http://127.0.0.1:8000/search/semantic?q=生成式AI"

# 相关文章（示例 ID=1）
curl "http://127.0.0.1:8000/articles/1/related"
```

### /web 分页参数
| 参数 | 默认 | 说明 |
| ---- | ---- | ---- |
| `page` | 1 | 第几页 (>=1) |
| `size` | 30 | 每页数量 (1~100) |
| `q` | 为空 | 标题/摘要模糊包含（小写匹配） |
| `tag` | 为空 | 标签精确匹配（auto_tags 拆分） |

示例：
```
http://127.0.0.1:8000/web?page=2&size=50&q=ai&tag=大模型
```

## 说明

脚本与 Web 简页仅用于快速验证和演示：
- 生产可替换为前端正式界面或接入 CMS。
- 当前 HTML 未做复杂缓存，适合数据量 < 数千条场景。
- 已支持分页 `page/size`，如需后端分页 API 可再扩展。

