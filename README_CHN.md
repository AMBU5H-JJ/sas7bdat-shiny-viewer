# SAS 数据集查看器（只读）

[English version](README.md)

把 `.sas7bdat` 拖进浏览器页面，即可查看变量标签、值标签映射、可筛选的数据预览和变量字典。
本工具仅用于只读核对：不修改原文件，不提供导出。
上传的文件只暂存在本机 R 会话的临时目录，关闭后自动清理。

## 1. 首次安装（每台电脑一次）

先安装 R（https://cran.r-project.org/），再在 R 或 RStudio 中运行：

```r
install.packages(c("shiny", "DT", "haven", "dplyr", "tibble"))
```

## 2. 启动

**Windows**：双击 `start_viewer_windows.bat`。
如果提示找不到 R，用记事本打开该文件，按顶部说明填入 `Rscript.exe` 的完整路径
（通常在 `C:\Program Files\R\R-x.x.x\bin\`）。

**macOS**：首次使用前，在"终端"中进入本文件夹运行一次：

```bash
chmod +x start_viewer_mac.command
```

之后双击 `start_viewer_mac.command`。第一次双击如果被系统安全设置拦截，
右键点击该文件，选择"打开"，在弹窗中再点"打开"放行一次，以后即可直接双击。

**RStudio**：打开 `app.R`，点右上角 **Run App**。

**终端**：

```bash
Rscript -e 'shiny::runApp("prog/utils/sas_viewer", launch.browser = TRUE)'
```

退出：关闭浏览器页面，再关闭命令行 / 终端窗口。

## 3. 使用要点

- 值标签（如 1=Male）存放在 `.sas7bcat` 格式目录里，不在 `.sas7bdat` 中。
  不上传格式目录时只显示原始编码；如果上游 `PROC FORMAT` 只存在 `WORK` 库、没有存到永久目录，就不会有值标签可显示。
- 页面顶部的状态行会显示实际映射了值标签的列数。上传了格式目录但列数为 0，通常是目录和数据集不对应。
- 标签显示乱码（如中文）时，在左侧 **Text encoding** 里换成 `GB18030` 或 `UTF-8`。
- 上传上限 500 MB。整份数据会读进内存，所需内存通常是文件大小的数倍。

## 4. 部署到服务器

以上方式数据都只在本机处理。如需部署到机构服务器（如 Posit Connect / Shiny Server）供多人访问，
数据会上传到服务器，须事先确认符合机构的数据治理和 PHI 合规要求。
