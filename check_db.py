#!/usr/bin/env python3
import sys
sys.path.append('backend')
from app.db.session import SessionLocal
from app.models.article import Article

db = SessionLocal()
try:
    # 查询国泰航空相关文章
    article = db.query(Article).filter(Article.title.like('%国泰航空%')).first()
    if article:
        print(f'文章ID: {article.id}')
        print(f'标题: {article.title}')
        print(f'URL: {article.url}')
        print(f'摘要长度: {len(article.summary or "")}')
        print(f'正文长度: {len(article.content or "")}')
        print(f'正文前500字符:')
        print((article.content or '')[:500])
        print('\n--- 摘要 ---')
        print(article.summary or '无摘要')
    else:
        print('未找到国泰航空相关文章')
        # 查看总共有多少篇文章
        total = db.query(Article).count()
        print(f'数据库中总共有 {total} 篇文章')
        # 随便取一篇看看
        sample = db.query(Article).first()
        if sample:
            print(f'示例文章标题: {sample.title}')
            print(f'示例文章正文长度: {len(sample.content or "")}')
            print(f'示例文章前200字符: {(sample.content or "")[:200]}')
finally:
    db.close()