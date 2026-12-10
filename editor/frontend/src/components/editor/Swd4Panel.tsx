import { useCallback, useEffect, useState } from "react"
import { Button } from "@/components/ui/button"
import { Skeleton } from "@/components/ui/skeleton"
import { ScrollArea } from "@/components/ui/scroll-area"
import { Empty, EmptyContent, EmptyDescription, EmptyHeader, EmptyMedia, EmptyTitle } from "@/components/ui/empty"
import { FileJsonIcon, FolderOpenIcon, PackageOpenIcon, RefreshCwIcon, FileIcon } from "lucide-react"
import { toast } from "sonner"
import { api, errText } from "@/lib/api"
import { cn } from "@/lib/utils"
import type { Project, RawFile } from "@/lib/types"

/** 黑龙方案的侧栏: 基础信息 + 方案目录里手写的内容文件清单 (编辑器不改它们, 保存时原样保留, 打包时一起进 .pod) */
export function Swd4Sidebar({ project, selected, onManifest }: { project: Project; selected: boolean; onManifest: () => void }) {
  const [files, setFiles] = useState<RawFile[] | null>(null)
  const [err, setErr] = useState("")
  const [busy, setBusy] = useState(false)
  const load = useCallback(() => {
    setBusy(true)
    setErr("")
    api.listProjectFiles(project).then(setFiles).catch((e) => setErr(errText(e))).finally(() => setBusy(false))
  }, [project])
  useEffect(() => { load() }, [project.dir])   // eslint-disable-line react-hooks/exhaustive-deps
  return (
    <div className="flex h-full flex-col">
      <button onClick={onManifest} className={cn("mx-2 flex items-center gap-2 rounded-md px-2 py-1.5 text-left text-sm hover:bg-sidebar-accent/60", selected && "bg-sidebar-accent ring-1 ring-primary/40")}>
        <PackageOpenIcon className="size-4 text-primary/80" />mod 信息
      </button>
      <div className="mx-2 mt-3 flex items-center gap-1">
        <span className="flex-1 px-2 text-xs text-muted-foreground">内容文件（手写）</span>
        <Button size="icon-sm" variant="ghost" aria-label="刷新" disabled={busy} onClick={load}><RefreshCwIcon className={cn(busy && "animate-spin")} /></Button>
        <Button size="icon-sm" variant="ghost" aria-label="打开方案目录" onClick={() => api.revealDir(project.dir).catch((e) => toast.error(errText(e)))}><FolderOpenIcon /></Button>
      </div>
      <ScrollArea className="min-h-0 flex-1">
        <div className="space-y-0.5 px-2 pb-3">
          {err && <p className="px-2 text-sm text-destructive">{err}</p>}
          {!files && !err && [0, 1, 2].map((i) => <Skeleton key={i} className="h-7 w-full" />)}
          {files && files.length === 0 && (
            <Empty className="border border-dashed p-4">
              <EmptyHeader>
                <EmptyMedia variant="icon"><FileJsonIcon /></EmptyMedia>
                <EmptyTitle className="text-sm">还没有内容文件</EmptyTitle>
                <EmptyDescription className="text-xs">把 events.json、maps/&lt;地图号&gt;.json 等按黑龙格式写好放进方案目录，再点刷新。</EmptyDescription>
              </EmptyHeader>
              <EmptyContent>
                <Button size="sm" variant="outline" onClick={() => api.revealDir(project.dir).catch((e) => toast.error(errText(e)))}><FolderOpenIcon />打开方案目录</Button>
              </EmptyContent>
            </Empty>
          )}
          {files?.map((f) => (
            <div key={f.path} className="flex h-7 items-center gap-2 rounded-md px-2 text-sm" title={f.path}>
              {f.path.endsWith(".json") ? <FileJsonIcon className="size-4 text-primary/80" /> : <FileIcon className="size-4 text-muted-foreground" />}
              <span className="min-w-0 flex-1 truncate">{f.path}</span>
              <span className="shrink-0 text-xs text-muted-foreground">{f.kind || `${(f.size / 1024).toFixed(1)} KB`}</span>
            </div>
          ))}
        </div>
      </ScrollArea>
    </div>
  )
}

/** 黑龙方案下面板位置的空状态: 积木 / 物品 / 怪物等面板生成的是苍之涛格式 */
export function Swd4Unsupported() {
  return (
    <Empty className="h-full">
      <EmptyHeader>
        <EmptyMedia variant="icon"><FileJsonIcon /></EmptyMedia>
        <EmptyTitle>黑龙暂不支持可视化编辑</EmptyTitle>
        <EmptyDescription>事件积木、物品、任务、怪物、战斗、队员等面板目前只适用于苍之涛。黑龙方案的内容请按黑龙格式手写成 JSON 放进方案目录（编辑器保存时原样保留），左边「原版」可以浏览黑龙的地图和事件指令作参考。</EmptyDescription>
      </EmptyHeader>
    </Empty>
  )
}
