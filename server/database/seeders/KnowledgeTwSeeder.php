<?php

namespace Database\Seeders;

use App\Models\Knowledge;
use Illuminate\Database\Seeder;

/**
 * 知识库繁体版（香港用词）：与简体同源，由简体定稿转换生成
 * database/seeders/data/knowledge-zh-tw.json，写入 language=zh-TW。
 * 简体更新后须重新生成 JSON 再重跑本种子；幂等按 (language, category, title)。
 */
class KnowledgeTwSeeder extends Seeder
{
    public function run(): void
    {
        $path = database_path('seeders/data/knowledge-zh-tw.json');
        $docs = json_decode((string) file_get_contents($path), true);
        if (!is_array($docs)) {
            $this->command?->warn("繁体知识库数据缺失或损坏：{$path}");
            return;
        }
        $now = time();
        foreach ($docs as $doc) {
            Knowledge::updateOrCreate(
                ['language' => 'zh-TW', 'category' => $doc['category'], 'title' => $doc['title']],
                [
                    'body' => $doc['body'],
                    'sort' => $doc['sort'],
                    'show' => true,
                    'created_at' => $now,
                    'updated_at' => $now,
                ]
            );
        }
    }
}
