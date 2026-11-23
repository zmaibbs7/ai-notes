# 大模型与生成式 AI

从概念地图入手，理解大语言模型如何处理输入、生成输出，以及模型如何训练和适配；再学习推理使用、应用构建、评估与安全。学习目标是把原理与实际使用联系起来，而不是从零训练一个真正的大模型。

## 学习路径

1. [大模型知识地图](01-overview/README.md)：认识基础模型、生成式 AI、模型与产品，以及能力和局限。
2. [输入与核心架构](02-architecture/README.md)：理解 Token、注意力、Transformer 与文本生成。配套[架构实验](02-architecture/architecture-lab.ipynb)。
3. [训练与适配](03-training/README.md)：理解预训练、后训练、微调及其他适配方式。配套[训练实验](03-training/training-lab.ipynb)。
4. [推理与使用](04-inference/README.md)：了解推理流程、生成参数、成本和使用方式。配套[推理实验](04-inference/inference-lab.ipynb)。
5. [应用基础](05-applications/README.md)：理解提示词、结构化输出、检索与工具调用。配套[应用实验](05-applications/applications-lab.ipynb)。
6. [评估、安全与实践](06-evaluation-safety/README.md)：学习效果评估、风险控制与生产力比较。配套[评估实验](06-evaluation-safety/evaluation-lab.ipynb)。

建议按顺序阅读；Markdown 可以独立阅读，Notebook 是可选的互动实验。实验使用简化数据和玩具模型，目的是观察原理，不代表真实大模型的完整实现或性能。

## 如何运行 Notebook

需要 Python 3.9 或以上版本，以及可运行 Python Notebook 的环境，例如 JupyterLab，或已配置 Python 内核的编辑器。若环境尚未安装 JupyterLab，可在自己的 Python 环境中安装并启动：

```bash
python3 -m pip install jupyterlab
python3 -m jupyterlab
```

在 JupyterLab 中打开对应的 `.ipynb` 文件，选择 Python 3 内核，然后按顺序运行所有单元格；也可以逐个运行和修改。安装 JupyterLab 可能需要联网，已有可用 Notebook 环境则无需安装。更多安装方式见 [Jupyter 官方说明](https://jupyter.org/install)。

各实验的数据和代码都在各自的 Notebook 中，实验代码只使用 Python 标准库，不依赖项目内其他文件、第三方训练框架、GPU、API 或模型下载。每个 Notebook 都会说明教学简化和观察结果的边界。

[返回 AI 通用基础](../README.md)
