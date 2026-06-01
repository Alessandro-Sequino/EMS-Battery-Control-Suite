# 🔋 EMS Battery Control Suite

> MATLAB framework for simulation and control of residential Battery Energy Storage Systems (BESS) coupled with PV plants.
> Implements and benchmarks **MPC** and **Deep Reinforcement Learning (DDPG)** against a greedy baseline, with a high-fidelity LFP degradation model.

![MATLAB](https://img.shields.io/badge/MATLAB-R2023b%2B-0076A8?style=flat-square&logo=mathworks)
![Toolboxes](https://img.shields.io/badge/Toolboxes-Optimization%20%7C%20RL-0076A8?style=flat-square)
![License](https://img.shields.io/badge/License-MIT-lightgrey?style=flat-square)
![University](https://img.shields.io/badge/Federico%20II-Napoli-C00000?style=flat-square)

---

## Overview

This project models a residential energy system comprising a **4.8 kWh LFP battery** and a PV plant. Three control strategies compete to minimize operating costs while preserving battery health over a configurable simulation horizon (default: 30 days).

| Strategy | Approach | Key characteristic |
|---|---|---|
| **MPC** | Model Predictive Control via `fmincon` | Predictive horizon, hard/soft constraints |
| **RL (DDPG)** | Deep Deterministic Policy Gradient | Learns cost–degradation trade-off from experience |
| **Greedy** | Heuristic baseline | Maximizes immediate self-consumption |

---

## ⚙️ Prerequisites

**MATLAB R2023b or later**, with the following toolboxes:

| Toolbox | Required for |
|---|---|
| Optimization Toolbox | MPC strategy (`fmincon`) |
| Reinforcement Learning Toolbox | DDPG training and inference |
| Statistics and Machine Learning Toolbox | Stochastic scenario generation |

> Pre-trained RL agents are included in `agents/`. You can run MPC and Greedy without the Reinforcement Learning Toolbox.

---

## 🚀 Key Features

**High-Fidelity Physical Model**
- Equivalent RC circuit for electrical dynamics
- Semi-empirical degradation model: cyclic aging (C-rate dependent) + calendar aging (temperature & SoC dependent)
- 4.8 kWh LFP pack — 2 × 2.4 kWh modules, 48 V nominal

**Control Algorithms**
- **MPC** — Constrained optimization via `fmincon`, configurable prediction horizon
- **RL (DDPG)** — Composite reward balancing energy cost, degradation penalty, and SoC violation
  - Observations: `SoC`, `SOH`, normalized load, normalized PV, time encoding (sin/cos)
  - Architecture: tanh activations, Glorot initialization
- **Greedy** — Heuristic baseline for benchmarking

**Analysis & Visualization**
- Unified comparison dashboard: costs (€), SOH trend, energy metrics
- Degradation breakdown: cyclic ($Z_\text{cyc}$) vs calendar ($Z_\text{cal}$) components
- SoC usage histograms and average daily profiles (Comparison Mode)

---

## 📂 Repository Structure

```text
EMS-Battery-Control-Suite/
├── main_launcher.m        # Entry point — interactive menu (start here)
├── setup_project.m        # Initializes paths and output folders
├── README.md
│
├── src/
│   ├── core/              # Physical models (BatteryModel.m, pvCellTemp.m)
│   ├── control/           # Algorithms: run_mpc.m, run_rl_test.m, run_greedy.m
│   ├── utils/             # Scenario generation (weather, stochastic loads)
│   └── tests/             # Plotting and comparison scripts
│
└── agents/
    ├── *.mat              # Pre-trained DDPG agents
    └── checkpoints/       # Intermediate training snapshots
```

---

## ▶️ Getting Started

```matlab
% 1. Clone the repository and open MATLAB in the project root
% 2. Add all paths
run('setup_project.m')

% 3. Launch the interactive menu
run('main_launcher.m')
```

**Menu options:**
- Options 1–3 — Run MPC / RL / Greedy simulation individually
- Option 7 — **Comparison Mode**: benchmarks all three strategies and generates the full report

---

## ⚙️ Configuration

All parameters are centralized in the `Cfg` structure inside `main_launcher.m`.

| Parameter | Default | Description |
|---|---|---|
| `Season` | `'winter'` | Affects PV generation and ambient temperature |
| `Horizon` | `720 h` | Simulation duration (30 days) |
| `Battery` | `4.8 kWh LFP` | 2 × 2.4 kWh modules, 48 V nominal |
| `P_max` | `3.0 kW` | Maximum inverter power |
| `Degradation` | LFP model | Includes replacement cost weight `w_penalty` |

---

## 📊 Results

> 📈 Run **Comparison Mode (Option 7)** to regenerate all plots and metrics.
> The table below shows representative results over a 30-day winter scenario.

| Strategy | Total Cost (€) | Final SOH (%) | Grid Import (kWh) |
|---|---|---|---|
| Greedy | — | — | — |
| MPC | — | — | — |
| RL (DDPG) | — | — | — |

<!-- Fill in with your actual simulation output. Even one row of real numbers here
     makes this project significantly more credible to any technical reviewer. -->

---

## Authors

Developed for the **System and Process Control** course — A.Y. 2025/2026  
[Università degli Studi di Napoli Federico II](https://www.unina.it)

| Name | GitHub |
|---|---|
| Alessandro Sequino | [@Alessandro-Sequino](https://github.com/Alessandro-Sequino) |
| Giovanna Originale di Criscio | — |
| Maria Pia Merini | — |

---

## License

[MIT](LICENSE) — free to use, modify, and distribute with attribution.
