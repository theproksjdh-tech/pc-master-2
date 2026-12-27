"""Case layout shared by all part models. These numbers mirror game/scripts/world_geo.gd (the world's
interaction points: slots, latches, lever, screws, cables) - keep them in step with it.
Metres, CASE coordinates: x = front (-X) .. rear/IO (+X), y = up, z = toward the open side / camera."""

MB_Z = -0.080                 # component side of the motherboard PCB
PCB_T = 0.0022
SX, SY = 0.100, 0.370         # CPU socket centre

ATX = (-0.047, 0.200, 0.142, 0.450)    # x0, x1, y0, y1
MATX = (-0.047, 0.200, 0.180, 0.450)   # the world's mATX ends at 0.196; ours reaches down to the SATA ports
HOLES_X = (-0.034, 0.082, 0.186)
HOLES_Y = (0.436, 0.292, 0.212, 0.152)  # ATX uses rows 0, 1, 3; mATX rows 0, 1, 2

RAM_X = (0.050, 0.040, 0.030, 0.020)   # slots A1 A2 B1 B2 (counted from the CPU)
RAM_USE = (0.040, 0.020)               # a two-stick kit sits in A2 and B2
RAM_Y0, RAM_Y1 = 0.302, 0.438

SLOT_Y = 0.246                          # PCIe x16 slot
PCIE_Y = 0.2475                         # mid plane of the graphics card PCB
PCIE_X0, PCIE_X1 = 0.028, 0.122
PCIE_LATCH = (0.022, 0.246, MB_Z + 0.008)
M2 = (0.090, 0.305)
ATX_PLUG = (-0.037, 0.330)
EPS_PLUG = (0.160, 0.440)
FAN_CPU = (0.060, 0.442)
FAN_SYS = (0.015, 0.442)
FRONT_X, FRONT_Y, FRONT_Y_MATX = -0.012, 0.155, 0.212
SATA = (-0.034, 0.190)
BATTERY = (0.102, 0.212)
LEVER_PIVOT = (0.129, 0.344, MB_Z + 0.006)
PLATE_PIVOT = (0.100, 0.398, MB_Z + 0.008)

SCREW_OFF = 0.037                       # cooler screws at SOCKET +- this
SCREW_Z = MB_Z + 0.030
COOL_FACE = MB_Z + 0.012                # cooler base contact face

CPU_Z0_LGA = MB_Z + 0.0050
CPU_Z0_PGA = MB_Z + 0.0087

TRAY_Z = -0.098                         # motherboard tray (front face)

CASE_X0, CASE_X1 = -0.222, 0.222
CASE_Y0, CASE_Y1 = 0.0, 0.48
CASE_Z0, CASE_Z1 = -0.11, 0.11
FEET_Y = -0.0085                        # the bench mat is a little below y = 0
FLOOR = 0.012                           # top of the case floor
COVER_Y = (0.226, 0.206)                # the two removable rear slot covers (nodes cover0, cover1)

PSU_X0, PSU_X1 = 0.058, 0.212
PSU_Y0, PSU_Y1 = 0.014, 0.100
PSU_Z0, PSU_Z1 = -0.075, 0.070

DRIVE_X = -0.130
DRIVE_TRAY_Y = 0.019                    # top of the drive tray the 3.5"/2.5" drives lie on


def board_outline(form):
    return ATX if form == "atx" else MATX


def standoffs(form):
    """Screw positions of the board (the case has standoffs at every one of both forms)."""
    rows = (0, 1, 3) if form == "atx" else (0, 1, 2)
    return [(x, HOLES_Y[r]) for r in rows for x in HOLES_X]
