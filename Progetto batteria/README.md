
# 🔋 EMS Battery Control Suite (MATLAB)

A complete framework for the simulation and control of residential Battery Energy Storage Systems (BESS) coupled with PV plants. 
The project implements and compares advanced control strategies, with a specific focus on realistic LFP (Lithium-Iron-Phosphate) battery degradation modeling.


## 🚀 Key Features

* **Advanced Physical Model:** Simulation of LFP batteries (4.8 kWh) featuring:
    * **Electrical Dynamics:** Equivalent RC circuit model.
    * **Realistic Degradation:** Semi-empirical model calculating **Cyclic** (C-rate dependent) and **Calendar** (Temperature & SoC dependent) aging separately.
* **Control Strategies:**
    * **MPC (Model Predictive Control):** Optimization based on `fmincon` with predictive horizon and constraint management (soft/hard).
    * **RL (Reinforcement Learning):** DDPG (Deep Deterministic Policy Gradient) agent trained to optimize the trade-off between operating costs and battery life.
    * **Greedy:** Heuristic baseline maximizing immediate self-consumption.
* **Comparative Analysis:** Unified dashboard to compare costs (€), SOH (State of Health), and energy metrics across different strategies.


## 📂 Repository Structure

```text
Battery Project/
├── main_launcher.m       # 🎮 ENTRY POINT: Main interactive menu
├── setup_project.m       # 🛠️ SETUP: Initializes paths and folders
├── README.md             # 📄 Documentation
│
├── src/                  # Source Code
│   ├── core/             # Physical models (BatteryModel.m, pvCellTemp.m)
│   ├── control/          # Algorithms (run_mpc, run_rl_test, run_greedy)
│   ├── utils/            # Scenario Generation (Weather, Stochastic Loads)
│   └── tests/            # Plotting and Comparison Scripts
│
└── agents/               # 🧠 Pre-trained RL Agents (.mat)
    └── checkpoints/      # Intermediate training saves


## ⚙️ Parameter Configuration

All parameters are centralized in the `Cfg` structure within `main_launcher.m`.

| Parameter       | Default Value   |             Description                        |
| **Season**      | 'winter'        | Affects PV generation and ambient Temperature. |
| **Horizon**     | 720 h (30 days) | Simulation duration.                           |
| **Battery**     | 4.8 kWh LFP     | 2 Modules of 2.4 kWh, 48V Nominal.             |
| **P_max**       | 3.0 kW          | Maximum inverter power.                        |
| **Degradation** | LFP Model       | Includes replacement costs (`w_penalty`).      |


## 📊 Outputs & Visualization

The system automatically generates standardized plots for each simulation:

1.   Energy Balance (Macro): Load vs PV overlay and battery flow management
2.   Internal State (Micro): Detailed analysis of Voltage ($V_t$), Current ($I$), and SoC
3.   Eco & Aging (Long Term)
4.   SOH (State of Health) trend
5.   Degradation breakdown ($Z_{cal}$ vs $Z_{cyc}$).
6.   Cumulative operating costs

The **Comparison Mode (Option 7)** also generates SoC usage histograms and average daily profiles.


## 🧠 Note on the RL Agent

The agent uses a **DDPG** algorithm with the following characteristics:
* **Observations:** SoC, SOH, Normalized Load, Normalized PV, Time (sin/cos).
* **Reward:** Composite function of Energy Cost + Degradation Cost + SoC Violation Penalty.
* **Architecture:** Neural networks with `tanh` activations for stability and `glorot` initialization.

**Author:** Alessandro Sequino, Giovanna Originale di Criscio, Maria Pia Merini
**University:** Università degli Studi di Napoli Federico II
**Course:** System and Process Control
**Academic Year:** 2025/2026