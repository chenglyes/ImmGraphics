# ImmGraphics

**Immediate Graphics Engine——从零实现的 CPU 软件光栅化渲染器**

ImmGraphics 是一个使用 C++ 从零实现的 3D 软件渲染项目。项目不调用 OpenGL、DirectX 或 Vulkan，而是由 CPU 完成顶点变换、三角形光栅化、属性插值、深度测试与逐像素着色，最终通过 Win32 GDI 将画面呈现到窗口。

> 项目源自毕业设计，目标是在不依赖图形 API 的前提下，完整理解并实现 GPU 渲染管线的核心环节。

<p align="center">
  <img src="docs/screenshots/phong.png" width="47%" alt="Phong 光照示例" />
  <img src="docs/screenshots/triangle.png" width="47%" alt="顶点颜色插值示例" />
</p>

<p align="center">
  <em>左：Phong 点光源光照与程序化几何；右：重心坐标插值产生的顶点颜色渐变</em>
</p>

## 核心特性

- **纯 CPU 软件渲染**：不依赖第三方图形库或数学库，仅使用 C++ 标准库与 Win32 API。
- **可编程着色器管线**：提供 `Shader` 抽象，支持顶点着色器与像素着色器，并通过类型化的 `VaryingData` 在阶段之间传递、插值数据。
- **完整三角形光栅化**：包围盒遍历、重心坐标内外测试、属性插值、Z-Buffer 深度测试与逐像素着色。
- **可配置的光栅化优化**：屏幕空间背面剔除；基于矩形四叉细分与角点包含性测试的快速光栅化路径。
- **自研数学库**：向量、矩阵、变换、三角形、矩形与颜色类型，支持视图矩阵、投影矩阵、视口矩阵，以及平移、旋转、缩放与矩阵求逆等。
- **程序化几何**：内置三角形、平面、立方体、球体、四面体生成，以及任意顶点与索引网格提交。
- **Phong 光照示例**：环境光、漫反射、高光与点光源衰减，并使用法线矩阵正确处理非均匀缩放。
- **平台与呈现抽象**：`RenderDevice`、`Window`、`RenderPipeline` 接口解耦渲染目标、窗口与管线；Win32 下使用 DIB 后台缓冲和 `BitBlt` 呈现。
- **工程化构建**：CMake 配置 `triangle` 与 `phong` 两个示例构建目标，并提供 MinGW 一键构建脚本。

项目约 3600 行 C++ 代码（包含核心库、示例与测试）。

## 渲染流程

```mermaid
flowchart LR
    A["顶点缓冲与索引缓冲"] --> B["顶点着色器<br/>VSMain"]
    B --> C["透视除法与视口变换"]
    C --> D["背面剔除"]
    D --> E["包围盒与自适应细分"]
    E --> F["重心坐标测试<br/>与 Varying 插值"]
    F --> G["像素着色器<br/>PSMain"]
    G --> H["Z-Buffer 深度测试"]
    H --> I["颜色与深度缓冲"]
    I --> J["Win32 GDI<br/>BitBlt 呈现"]
```

## 技术实现

### 坐标与变换

- 采用右手坐标系，`+Y` 向上、`-Z` 为相机前方。
- 数学库实现 `Vec2`、`Vec3`、`Vec4`、`Matrix3`、`Matrix4`，提供 LookAt 视图矩阵、透视投影与正交投影矩阵、视口变换、平移、旋转与缩放等。
- `Matrix4` 支持行列式、转置与求逆；求逆采用 LU 分解实现，用于构造法线矩阵。
- 向量与矩阵的相等比较使用统一精度阈值 `Math::Precision`，避免直接使用 `==`。

### 可编程着色器与属性插值

```cpp
class Shader
{
public:
    virtual Vec3 VSMain(const Vertex& vertex, VaryingData& varying) = 0;
    virtual Vec3 PSMain(VaryingData& varying) = 0;
};
```

- 顶点着色器接收位置、颜色、法线与 UV，输出 NDC 坐标，并可向 `VaryingData` 写入自定义数据。
- `VaryingData` 按类型提供 `U1`、`F1`、`F2`、`F3`、`F4` 五种命名通道，分别对应无符号整数、`float`、`Vec2`、`Vec3`、`Vec4`。
- 光栅化阶段使用屏幕空间重心坐标对三个顶点的 Varying 数据进行线性插值，再交给像素着色器。
- 顶点缓冲与索引缓冲使用项目自实现的 `Container<T>` 动态数组，按 1.5 倍容量增长，减少对 STL 容器的依赖。

### 光栅化与深度测试

- 根据三角形包围盒确定扫描范围，并限制到屏幕边界内。
- 通过重心坐标判断像素是否位于三角形内部，同时得到插值权重。
- 使用 Z-Buffer 进行逐像素深度测试，Z 值同样由重心坐标插值得到；初始深度为 `1.0`，近处像素覆盖远处像素。
- 背面剔除通过屏幕空间二维叉积判断三角形朝向，可通过 `SetBackCulled` 动态开启或关闭。

### 自适应快速光栅化

`SetFastSampled(true)` 会启用另一条光栅化路径：

- 将三角形包围盒作为初始矩形放入队列。
- 对尺寸大于 `49 x 49` 的矩形四等分，并检测各子矩形四个内缩角点是否落在三角形内。
- 只保留包含三角形区域的子矩形，直到矩形足够小后再逐像素遍历。

该策略以区域包含性测试跳过大量空白像素，减少无效的重心坐标计算与像素着色调用。

### 几何生成与光照

- `Renderer` 统一收集顶点与索引，通过 `Mesh` 提交任意网格；同时提供 `Triangle`、`Plane`、`Box`、`Sphere`、`Tetrahedron` 等程序化图元。
- 立方体与四面体按面生成法线，球体按经纬度生成平滑法线。
- 示例中的 Phong 着色器实现环境光、漫反射、高光三项，并支持点光源的常数、线性与二次衰减。
- 法线通过模型矩阵的逆转置矩阵变换，保证在非均匀缩放下仍能正确参与光照计算。

### Win32 呈现

- `Win32Window` 使用 `CreateDIBSection` 创建 32 位 DIB 作为后台颜色缓冲，渲染结果通过 `BitBlt` 拷贝到窗口设备上下文。
- `WM_PAINT`、窗口创建与消息循环封装在平台层，上层只依赖 `Window` 与 `RenderDevice` 接口。
- `triangle` 与 `phong` 示例将渲染任务放在独立线程中执行，主线程负责窗口消息处理与画面呈现。

## 主要代码结构

```text
ImmGraphics/
├── CMakeLists.txt              # CMake 构建配置
├── CMakeSettings.json          # Visual Studio CMake 配置
├── build_mingw.bat             # MinGW-w64 一键构建脚本
├── include/
│   ├── gmath.h                 # 向量、矩阵、变换、三角形等数学类型
│   ├── vertex.h                # Vertex、VertexBuffer、IndexBuffer
│   ├── device.h                # RenderDevice 接口与 MemoryDevice
│   ├── window.h                # Window 抽象
│   ├── platforms/win32.h       # Win32Window
│   ├── pipeline.h              # RenderPipeline 抽象
│   ├── pipelines/
│   │   ├── shader.h            # Shader 与 VaryingData
│   │   └── shaderpip.h         # ShaderPipeline
│   ├── renderer.h              # Renderer 与程序化图元
│   ├── camera.h                # 基于欧拉角的相机
│   ├── debug.h                 # 计时、测试与调试宏
│   └── uitls.h                 # Container 与断言宏
├── src/                        # 对应实现
├── test/
│   ├── triangle.cpp            # 顶点颜色插值示例
│   └── phong.cpp               # Phong 光照示例
└── docs/screenshots/           # 渲染效果图
```

## 构建与运行

### 环境要求

- Windows 10 与 11（x64）
- 支持 C++14 及以上的编译器：MinGW-w64（GCC）或 MSVC
- CMake 3.5+（可选）

### 方式一：MinGW 一键构建（推荐）

```bat
build_mingw.bat
```

- 脚本默认使用 `%LOCALAPPDATA%\Programs\mingw64` 下的 MinGW-w64，也支持回退到 PATH 中的 `g++`。
- 可通过环境变量 `MINGW_PREFIX` 指定其他 MinGW-w64 安装目录。
- 产物输出到 `out\build\mingw-Release\`。

### 方式二：CMake

```bash
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build
```

使用 Visual Studio 生成器时：

```bat
cmake -S . -B build -G "Visual Studio 17 2022"
cmake --build build --config Release
```

### 构建目标与运行

| 目标             | 说明                                                                        |
| ---------------- | --------------------------------------------------------------------------- |
| `triangle.exe` | 三角形顶点颜色插值示例                                                      |
| `phong.exe`    | Phong 点光源光照示例，包含立方体、球体、四面体以及由盒体缩放构成的地面与墙面 |

直接运行对应的可执行文件即可，示例程序会创建 Win32 窗口并显示渲染结果。

## 说明

- 项目定位为图形学原理实践：渲染全程由 CPU 完成，重点在于管线结构、光栅化算法与接口设计，而非与 GPU 渲染性能竞争。
- 核心数学类型、光栅化与着色逻辑均为项目内自行实现，便于按需修改和扩展。
