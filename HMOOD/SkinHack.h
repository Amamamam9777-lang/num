#pragma once
// ============================================================================
// SkinHack.h — порт скин-хака ESA_IOSS в num-main
// Раздел меню: SkinHack
// ============================================================================
#ifndef SKINHACK_H
#define SKINHACK_H

#include <stdbool.h>
#include <stdint.h>

// Таблица выбранного скина для каждого оружия / предмета.
// 0 = дефолтный скин, дальше — варианты из таблиц (см. SkinHack.mm).
struct SkinHackSkinTable {
    int ACE32 = 0;
    int AKM = 0;
    int AUG = 0;
    int AWM = 0;
    int Bigfoot = 0;
    int Bizon = 0;
    int Boat = 0;
    int Buggy = 0;
    int CoupeRP = 0;
    int DP28 = 0;
    int Dacia = 0;
    int Groza = 0;
    int K98 = 0;
    int M16A4 = 0;
    int M24 = 0;
    int M249 = 0;
    int M416 = 0;
    int M762 = 0;
    int MG3 = 0;
    int MK14 = 0;
    int MiniBus = 0;
    int Mirado = 0;
    int Moto = 0;
    int OMirado = 0;
    int P90 = 0;
    int Pan = 0;
    int Parachute = 0;
    int QBZ = 0;
    int Scar = 0;
    int Thompson = 0;
    int UAZ = 0;
    int UMP = 0;
    int UZI = 0;
    int Vector = 0;
    int XSuits = 0;
};

struct SkinHackConfig {
    // --- категории ---
    bool WeaponSkins   = true;
    bool VehicleSkins  = true;
    bool Outfit        = true;
    bool Bagg          = true;
    bool Helmett       = true;
    bool Parachute     = false;
    bool Emote         = false;
    bool DeadBox       = false;
    bool AntiCheat     = true;
    // --- выбор внешнего вида ---
    int  xsuit  = 0;
    int  bag    = 1;
    int  helmet = 1;
    int  emote  = 0;
    SkinHackSkinTable Skin;
    // --- флаги по типам оружия (как в ESA) ---
    bool CoupeRB = false;
    bool Dacia = false;
    bool UAZ = false;
    bool MiniBus = false;
    bool BigFoot = false;
    bool Boat = false;
    bool Mirado = false;
    bool Buggy = false;
    bool OMirado = false;
    bool Moto = false;
    bool Face = false;
    bool M416 = true;
    bool M4168 = true;
    bool M4169 = true;
    bool M4161 = true;
    bool M4162 = true;
    bool M4163 = true;
    bool M4164 = true;
    bool AKM = true;
    bool AKM1 = true;
    bool AKM2 = true;
    bool AKM3 = true;
    bool AKM4 = true;
    bool AKM5 = true;
    bool AKM6 = true;
    bool MK14 = true;
    bool MK145 = true;
    bool MK146 = true;
    bool MK147 = true;
    bool MK148 = true;
    bool MK149 = true;
    bool MK140 = true;
    bool mg31 = true;
    bool mg32 = true;
    bool mg33 = true;
    bool mg34 = true;
    bool mg35 = true;
    bool mg36 = true;
    bool P90 = true;
    bool P901 = true;
    bool P902 = true;
    bool P903 = true;
    bool P904 = true;
    bool P905 = true;
    bool P906 = true;
    bool SCARL = true;
    bool SCARL1 = true;
    bool SCARL2 = true;
    bool SCARL3 = true;
    bool SCARL4 = true;
    bool SCARL5 = true;
    bool SCARL6 = true;
    bool M762 = true;
    bool M7621 = true;
    bool M7622 = true;
    bool M7623 = true;
    bool M7624 = true;
    bool M7625 = true;
    bool M7626 = true;
    bool AWM = true;
    bool AWM1 = true;
    bool AWM2 = true;
    bool AWM3 = true;
    bool AWM4 = true;
    bool AWM5 = true;
    bool AWM6 = true;
    bool KAR98 = true;
    bool KAR981 = true;
    bool KAR982 = true;
    bool KAR983 = true;
    bool KAR984 = true;
    bool KAR985 = true;
    bool KAR986 = true;
    bool M24 = true;
    bool M241 = true;
    bool M242 = true;
    bool M243 = true;
    bool M244 = true;
    bool M245 = true;
    bool M246 = true;
    bool M16 = true;
    bool M161 = true;
    bool M162 = true;
    bool M163 = true;
    bool M164 = true;
    bool M165 = true;
    bool M166 = true;
    bool M249 = true;
    bool M2491 = true;
    bool M2492 = true;
    bool M2493 = true;
    bool M2494 = true;
    bool M2495 = true;
    bool M2496 = true;
    bool MG3 = true;
    bool DP28 = true;
    bool DP281 = true;
    bool DP282 = true;
    bool DP283 = true;
    bool DP284 = true;
    bool DP285 = true;
    bool DP286 = true;
    bool GROZA = true;
    bool GROZA1 = true;
    bool GROZA2 = true;
    bool GROZA3 = true;
    bool GROZA4 = true;
    bool GROZA5 = true;
    bool GROZA6 = true;
    bool AUG = true;
    bool AUG1 = true;
    bool AUG2 = true;
    bool AUG3 = true;
    bool AUG4 = true;
    bool AUG5 = true;
    bool AUG6 = true;
    bool PAN = false;
    bool UZI = true;
    bool UZI1 = true;
    bool UZI2 = true;
    bool UZI3 = true;
    bool UZI4 = true;
    bool UZI5 = true;
    bool UZI6 = true;
    bool UMP = true;
    bool UMP1 = true;
    bool UMP2 = true;
    bool UMP3 = true;
    bool UMP4 = true;
    bool UMP5 = true;
    bool UMP6 = true;
    bool TOMMY = false;
    bool BIZON = false;
    bool ACE32 = true;
    bool ACE321 = true;
    bool ACE322 = true;
    bool ACE323 = true;
    bool ACE324 = true;
    bool ACE325 = true;
    bool ACE326 = true;
    bool VECTOR = false;
};

extern bool SkinHackEnabled;          // общий выключатель раздела
extern SkinHackConfig SHCfg;          // настройки, меню пишет прямо сюда

// индексы оружия/предметов для комбо-боксов
enum SkinHackTarget {
    SHG_AKM,
    SHG_M416,
    SHG_Scar,
    SHG_M762,
    SHG_AWM,
    SHG_K98,
    SHG_M24,
    SHG_DP28,
    SHG_M249,
    SHG_MG3,
    SHG_Groza,
    SHG_AUG,
    SHG_M16A4,
    SHG_UZI,
    SHG_UMP,
    SHG_Vector,
    SHG_Thompson,
    SHG_Bizon,
    SHG_ACE32,
    SHG_MK14,
    SHG_P90,
    SHG_Pan,
    SHG_QBZ,
    SHG_Moto,
    SHG_Dacia,
    SHG_UAZ,
    SHG_Buggy,
    SHG_MiniBus,
    SHG_Mirado,
    SHG_OMirado,
    SHG_CoupeRP,
    SHG_Bigfoot,
    SHG_Boat,
    SHG_XSuits,
    SHG_Parachute,
    SHG_COUNT
};

const char* SkinHackTargetName(int target);
int  SkinHackTargetVariants(int target);   // сколько вариантов доступно
int  SkinHackTargetGet(int target);
void SkinHackTargetSet(int target, int value);

bool SkinHackSavedEnabled();
void SkinHackPersistEnabled(bool on);
void SkinHackScheduleCrash();
bool SkinHackCrashDue();
void SkinHackLoadSettings(void);
void SkinHackSaveSettings(void);
void SkinHackResetApplyState(void);
void SkinHackTick(void* localPlayer, void* localPlayerController);
void SkinHackApplyAntiCheat(void* localPlayer, void* localPlayerController);

#endif // SKINHACK_H