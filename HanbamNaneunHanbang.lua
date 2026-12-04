SpecGearSwapDB = SpecGearSwapDB or {}
local UpdateMinimapDisplay -- 미니맵 버튼 아이콘/텍스트 갱신용 (아래서 실제 함수 대입)
local ApplyMinimapScale    -- 설정창에서 버튼 크기 조절용 (아래서 실제 함수 대입)
local GetHeroTalentInfo    -- 현재 활성화된 영웅특성 이름/아이콘 조회용 (아래서 실제 함수 대입)
local HERO_TALENT_ICON_PATHS -- 영웅특성 이름 -> 아이콘 경로 매핑 테이블 (아래서 실제 값 대입)
local ResolveHeroIcon      -- 영웅특성 이름/원본아이콘으로 실제 표시 가능한 아이콘을 찾아주는 함수 (아래서 실제 함수 대입)
local ReloadSavedSettings  -- 저장된 설정(버튼 위치/크기/잠금)을 로그인 후 다시 적용하는 함수 (미니맵 블록에서 실제 함수 대입)
local SGSX = {}            -- 새 기능(금고/쐐기/로드아웃/현황판/검색) 모음. 로컬 변수 200개 제한을 피하려고 한 테이블에 모음

-- ===== 한밤(12.0) 대응: 전문화 API 호환 래퍼 =====
-- GetSpecialization / GetSpecializationInfo / GetNumSpecializations 는 11.2부터 deprecated(삭제 예고)라서
-- C_SpecializationInfo 쪽을 먼저 쓰고, 없을 때만 예전 전역 함수로 폴백함.
-- (아래에서 같은 이름의 local 함수로 가려놓았기 때문에 파일 안의 기존 호출은 전부 이 래퍼를 거침)
local SpecInfoAPI = C_SpecializationInfo

local function GetSpecialization(...)
    if SpecInfoAPI and SpecInfoAPI.GetSpecialization then
        return SpecInfoAPI.GetSpecialization(...)
    end
    if _G.GetSpecialization then return _G.GetSpecialization(...) end
end

local function GetSpecializationInfo(...)
    if SpecInfoAPI and SpecInfoAPI.GetSpecializationInfo then
        return SpecInfoAPI.GetSpecializationInfo(...)
    end
    if _G.GetSpecializationInfo then return _G.GetSpecializationInfo(...) end
end

local function GetNumSpecializations(...)
    if SpecInfoAPI and SpecInfoAPI.GetNumSpecializations then
        return SpecInfoAPI.GetNumSpecializations(...)
    end
    if _G.GetNumSpecializations then return _G.GetNumSpecializations(...) end
    return 0
end

local function SetSpecializationCompat(index)
    if SpecInfoAPI and SpecInfoAPI.SetSpecialization then
        return SpecInfoAPI.SetSpecialization(index)
    end
    if _G.SetSpecialization then return _G.SetSpecialization(index) end
end

-- 이 서버는 숫자 FileDataID 텍스처를 못 그림(스펙 아이콘도 그래서 하드코딩 테이블을 씀).
-- 영웅특성 아이콘은 C_Traits.GetSubTreeInfo가 숫자 ID를 주는 경우가 많아서,
-- 문자열 경로가 아니면 아예 아이콘을 표시하지 않고 텍스트만 보여줌 (깨진 흰 네모 방지).
local function IsUsableIconPath(icon)
    return type(icon) == "string" and icon ~= ""
end

-- 게임이 주는 특성 이름에 안 보이는 색상 코드(|cffxxxxxx...|r)나 앞뒤 공백이 섞여 있으면
-- 테이블 키랑 정확히 안 맞아서 매칭이 실패할 수 있어서, 비교 전에 깨끗하게 정리해줌.
local function CleanHeroName(s)
    if type(s) ~= "string" then return s end
    s = s:gsub("|c%x%x%x%x%x%x%x%x", "")
    s = s:gsub("|r", "")
    s = s:gsub("^%s+", ""):gsub("%s+$", "")
    if s == "" then return nil end
    return s
end

local function GetDB()
    local key = UnitName("player") .. "-" .. GetRealmName()
    SpecGearSwapDB[key] = SpecGearSwapDB[key] or {}
    return SpecGearSwapDB[key]
end

local popup = CreateFrame("Frame", "HanbamPopup", UIParent)
popup:SetSize(700, 120)
popup:SetPoint("TOP", UIParent, "TOP", 0, -150)
popup:SetFrameStrata("HIGH")
popup:Hide()

local bg = popup:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints()
bg:SetColorTexture(0, 0, 0, 0.6)

local title = popup:CreateFontString(nil, "OVERLAY")
do
    local fontPath = select(1, GameFontNormal:GetFont())
    title:SetFont(fontPath, 34, "OUTLINE")
end
title:SetPoint("TOP", popup, "TOP", 0, -14)
title:SetTextColor(1, 0.82, 0)

local sub = popup:CreateFontString(nil, "OVERLAY")
do
    local fontPath = select(1, GameFontNormal:GetFont())
    sub:SetFont(fontPath, 22, "OUTLINE")
end
sub:SetPoint("TOP", title, "BOTTOM", 0, -12)

-- 영웅특성 아이콘 (등록된 정보가 있을 때만 표시) - 테두리를 아이콘보다 먼저(아래) 그려야 함
local popupHeroIconBorder = popup:CreateTexture(nil, "ARTWORK", nil, 1)
popupHeroIconBorder:SetSize(72, 72)
popupHeroIconBorder:SetPoint("LEFT", popup, "LEFT", 14, 0)
popupHeroIconBorder:SetTexture("Interface\\Common\\WhiteIconFrame")
popupHeroIconBorder:Hide()

local popupHeroIcon = popup:CreateTexture(nil, "ARTWORK", nil, 2)
popupHeroIcon:SetSize(64, 64)
popupHeroIcon:SetPoint("CENTER", popupHeroIconBorder, "CENTER", 0, 0)
popupHeroIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
popupHeroIcon:Hide()

local ag = popup:CreateAnimationGroup()
local fadeIn = ag:CreateAnimation("Alpha")
fadeIn:SetFromAlpha(0) fadeIn:SetToAlpha(1) fadeIn:SetDuration(0.3) fadeIn:SetOrder(1)
local hold = ag:CreateAnimation("Alpha")
hold:SetFromAlpha(1) hold:SetToAlpha(1) hold:SetDuration(3.5) hold:SetOrder(2)
local fadeOut = ag:CreateAnimation("Alpha")
fadeOut:SetFromAlpha(1) fadeOut:SetToAlpha(0) fadeOut:SetDuration(0.8) fadeOut:SetOrder(3)
ag:SetScript("OnFinished", function() popup:Hide() end)

local function ShowPopup(specName, gearName, talentName, heroName, heroIcon, force)
    -- 설정에서 중앙 문구를 꺼둔 경우엔 안 띄움 (/hb test 미리보기는 force=true 로 항상 띄움)
    if not force and SpecGearSwapDB.popupTextEnabled == false then return end

    title:SetText((specName or "스펙") .. " 전환")

    local talentText = talentName and ("특성: " .. talentName) or ""
    if heroName then
        talentText = talentText .. ((talentText ~= "") and "   " or "")
            .. ("|cff66ccff영웅특성: " .. heroName .. "|r")
    end
    sub:SetText((gearName and ("장비: " .. gearName) or "장비: -") .. "   " .. talentText)

    local resolvedIcon = ResolveHeroIcon(heroName, heroIcon)
    if resolvedIcon then
        popupHeroIcon:SetTexture(resolvedIcon)
        popupHeroIcon:Show()
        popupHeroIconBorder:Show()
    else
        popupHeroIcon:Hide()
        popupHeroIconBorder:Hide()
    end

    popup:Show()
    ag:Stop()
    ag:Play()
end

local function RegisterCurrent(setName)
    local db = GetDB()
    local specIndex = GetSpecialization()
    if not specIndex then
        print("|cffff0000[한밤나는한방]|r 스펙 확인 불가")
        return
    end
    local specID = GetSpecializationInfo(specIndex)
    local configID = C_ClassTalents.GetLastSelectedSavedConfigID(specID)
    local configInfo = configID and C_Traits.GetConfigInfo(configID)

    -- PvP 특성 세트 (있으면)
    local pvpConfigID
    if C_ClassTalents.GetLastSelectedSavedPvpConfigID then
        local ok, result = pcall(C_ClassTalents.GetLastSelectedSavedPvpConfigID, specID)
        if ok then pvpConfigID = result end
    end

    -- 영웅특성 (등록 시점에 "현재" 활성화된 스펙 기준으로 조회 - 등록은 항상 해당 스펙일 때 하므로 정확함)
    local heroName, heroIcon
    if GetHeroTalentInfo then
        heroName, heroIcon = GetHeroTalentInfo()
    end

    db[specIndex] = {
        gear = setName,
        talent = configID,
        talentName = configInfo and configInfo.name or nil,
        pvpTalent = pvpConfigID,
        heroName = heroName,
        heroIcon = heroIcon,
    }
    local specName = select(2, GetSpecializationInfo(specIndex))
    print(("|cff00ff00[한밤나는한방]|r %s%s 등록완료 - 장비: %s / 특성: %s%s%s")
        :format(ResolveHeroIcon(heroName, heroIcon) and ("|T" .. ResolveHeroIcon(heroName, heroIcon) .. ":14:14:0:-1|t ") or "", specName, setName,
            db[specIndex].talentName or "?",
            heroName and (" / 영웅특성: " .. heroName) or "",
            pvpConfigID and " (PvP특성 포함)" or ""))
    if UpdateMinimapDisplay then UpdateMinimapDisplay() end

    -- 등록 시점에 영웅특성 API가 아직 준비 안 돼서 못 잡았을 경우 대비 -
    -- 잠시 후 한 번 더 조회해서 값이 새로 잡히면 자동으로 채워넣음 (수동 재등록 불필요하게)
    if not heroName and GetHeroTalentInfo then
        local pendingSpecIndex, pendingSetName = specIndex, setName
        C_Timer.After(1.5, function()
            local entry = db[pendingSpecIndex]
            if not entry or entry.gear ~= pendingSetName or entry.heroName then return end
            local retryName, retryIcon = GetHeroTalentInfo()
            if retryName then
                entry.heroName = retryName
                entry.heroIcon = retryIcon
                print(("|cff00ff00[한밤나는한방]|r 영웅특성 뒤늦게 감지되어 보정함 - %s"):format(retryName))
                if UpdateMinimapDisplay then UpdateMinimapDisplay() end
            end
        end)
    end
end

local SLOT_NAMES_KR = {
    [1] = "머리", [2] = "목", [3] = "어깨", [4] = "셔츠", [5] = "가슴",
    [6] = "허리", [7] = "다리", [8] = "발", [9] = "손목", [10] = "손",
    [11] = "반지1", [12] = "반지2", [13] = "장신구1", [14] = "장신구2",
    [15] = "등", [16] = "주무기", [17] = "보조무기", [18] = "원거리", [19] = "문장",
}

-- 장비세트가 실제로 다 착용됐는지 확인 (착용 직후엔 서버 처리가 덜 끝났을 수 있어서 0.6초 뒤 확인,
-- 아직이면 1.2초 뒤 한 번 더 확인하고 그래도 아니면 실패로 판단)
-- isEquipped = "무시(ignore)된 슬롯을 뺀 모든 슬롯이 착용됨" 이라서, 무시 슬롯이 있는 세트도 오탐 없이 판정됨
local function VerifyGearApplied(gearName, onDone)
    local id = gearName and C_EquipmentSet.GetEquipmentSetID(gearName)
    if not id then
        onDone(true, nil) -- 확인할 장비세트가 없으면(=애초에 장비 미지정) 실패로 안 침
        return
    end

    local function CheckOnce(delay, isFinal)
        C_Timer.After(delay, function()
            local setName, _, _, isEquipped = C_EquipmentSet.GetEquipmentSetInfo(id)
            if not setName or isEquipped then
                onDone(true, nil)
                return
            end
            if not isFinal then
                -- 무기 타입 전환(2H<->1H+방패) + 고핑 상황에서는 첫 확인 시점에 아직 서버 처리가
                -- 안 끝났을 수 있어서, 바로 실패로 단정하지 않고 한 번 더 늦게 재확인함
                CheckOnce(1.2, true)
                return
            end
            -- 최종 실패: 어느 부위가 안 맞는지 정리 (0=비우기, 1=무시 슬롯 같은 특수값은 건너뜀)
            local failedSlots = {}
            local itemIDs = C_EquipmentSet.GetItemIDs(id)
            if itemIDs then
                for slot, itemID in pairs(itemIDs) do
                    if type(itemID) == "number" and itemID > 1 and GetInventoryItemID("player", slot) ~= itemID then
                        table.insert(failedSlots, SLOT_NAMES_KR[slot] or ("부위" .. slot))
                    end
                end
            end
            onDone(false, failedSlots)
        end)
    end
    CheckOnce(0.6, false)
end

local function ReportGearFailure(gearName, failedSlots)
    local slotText = (failedSlots and #failedSlots > 0) and table.concat(failedSlots, ", ") or "알 수 없음"
    print(("|cffff0000[한밤나는한방]|r 장비 장착 실패! (%s) - 실패 부위: %s / 인벤토리에 아이템이 없는지 확인하세요.")
        :format(gearName, slotText))
    -- 중앙 문구를 꺼둔 상태 등으로 아직 한 번도 텍스트가 안 채워졌으면 GetText()가 nil일 수 있음
    sub:SetText((sub:GetText() or "") .. ("  |cffff0000[장착 실패: %s]|r"):format(slotText))
end

-- LoadConfig 호출 자체가 PLAYER_SPECIALIZATION_CHANGED을 다시 유발하는 서버라서,
-- 그 자기유발(메아리) 이벤트만 걸러내기 위한 장치. 시간 + "그때 스펙이 방금 적용한 스펙과 같은가"를
-- 같이 봐서, 스펙이 다르면(=사용자가 진짜로 또 바꾼 것) 절대 안 씹음.
-- 자동 전환 경로뿐 아니라 /hb gear 직접 호출 때도 걸려야 해서 DoApply 안에서 설정함.
local sgsSuppressEventsUntil = 0
local sgsSuppressExpectedSpec = nil

-- 새 트리거가 들어오면 이전 트리거의 예약을 무효화하기 위한 세대 토큰
local sgsApplyGen = 0

-- 등록된 스펙 정보를 실제로 적용하는 유일한 함수 (자동 전환 / /hb gear 둘 다 이걸 씀):
--   장비 교체 -> (0.3초 뒤) 특성 로드 -> 중앙 문구 즉시 표시 -> 장착 검증
-- 마지막으로 "확인된" 현재 스펙. 지역이동/구렁 입장 같은 로딩 때 스펙이 안 바뀌었는데도
-- PLAYER_SPECIALIZATION_CHANGED가 뜨는 경우가 있어서, 스펙이 실제로 바뀐 이벤트만 처리하려고 씀
local sgsLastSpec = nil

local sgsApplySeq = 0 -- DoApply가 불릴 때마다 증가. 늦게 도착한 이전 적용의 특성로드/검증 결과가 새 적용에 끼어드는 것 방지
local function DoApply(spec, info)
    if InCombatLockdown() then
        print("|cffff0000[한밤나는한방]|r 전투 중에는 장비/특성을 바꿀 수 없어서 건너뜁니다.")
        return
    end

    sgsApplySeq = sgsApplySeq + 1
    local mySeq = sgsApplySeq
    sgsLastSpec = spec
    sgsSuppressEventsUntil = GetTime() + 6.0
    sgsSuppressExpectedSpec = spec

    if info.gear then
        local setID = C_EquipmentSet.GetEquipmentSetID(info.gear)
        if setID then
            C_EquipmentSet.UseEquipmentSet(setID)
        end
    end

    -- 장비 교체 요청이 먼저 서버로 나가도록 살짝 텀을 두고 특성 로드 (고핑 시 동시 요청 충돌 방지)
    C_Timer.After(0.3, function()
        if mySeq ~= sgsApplySeq then return end -- 그새 더 새로운 적용이 시작됨 - 옛 특성을 다시 걸면 안 됨
        if InCombatLockdown() then return end
        if info.talent then
            C_ClassTalents.LoadConfig(info.talent, true)
        end
        if info.pvpTalent then
            pcall(C_ClassTalents.LoadConfig, info.pvpTalent, true)
        end
    end)

    local specName = select(2, GetSpecializationInfo(spec)) or info.gear or "스펙"
    ShowPopup(specName, info.gear, info.talentName, info.heroName, info.heroIcon)

    VerifyGearApplied(info.gear, function(ok, failedSlots)
        if mySeq ~= sgsApplySeq then return end -- 이미 새 적용이 시작됐으면 이 검증 결과는 의미 없음(오탐 방지)
        if not ok then ReportGearFailure(info.gear, failedSlots) end
    end)
end

-- 1) 특성 버튼을 누르면(트리거) 대기만 함
-- 2) 대기시간(기본 5.3초, 설정창에서 조절) 지나면 장비+특성 적용
-- 3) 그 즉시 중앙 문구 표시 (DoApply)
-- 목표 스펙은 "대기 끝난 뒤에 다시 물어보지" 않고 트리거가 들어온 순간 확정해둠:
--   - 메뉴클릭/역할팝업처럼 우리가 직접 SetSpecialization을 부른 경우는 그 값을 그대로 잠가둠
--     (이때 GetSpecialization()은 아직 이전 값을 돌려줄 수 있음)
--   - 이벤트로 들어온 경우는 그 시점의 GetSpecialization() 값을 씀 (여러 번 오면 마지막 값)
local sgsPendingSpec = nil
local sgsPendingLocked = false
local function TriggerApplyForSpec(src, knownSpec)
    if knownSpec then
        sgsPendingSpec = knownSpec
        sgsPendingLocked = true
    elseif not sgsPendingLocked then
        sgsPendingSpec = GetSpecialization()
    end

    local delay = SpecGearSwapDB.applyDelay or 5.3
    sgsApplyGen = sgsApplyGen + 1
    local myGen = sgsApplyGen
    C_Timer.After(delay, function()
        if myGen ~= sgsApplyGen then return end -- 그새 트리거가 또 왔으면 이 예약은 취소(마지막 것만 실행)
        local spec = sgsPendingSpec
        sgsPendingSpec = nil
        sgsPendingLocked = false
        if not spec then return end
        local info = GetDB()[spec]
        if not (info and info.gear) then return end
        DoApply(spec, info)
    end)
end

-- /hb gear <장비세트이름>: 그 장비세트가 등록된 스펙의 장비+특성을 한 번에 적용
-- (같은 세트를 여러 스펙에 등록했으면 현재 스펙 것을 우선 사용)
local function ApplyByGearName(gearName)
    local id = C_EquipmentSet.GetEquipmentSetID(gearName)
    if not id then
        print("|cffff0000[한밤나는한방]|r 장비세트를 찾을 수 없습니다: " .. gearName)
        return
    end

    local db = GetDB()
    local curSpec = GetSpecialization()
    if curSpec and db[curSpec] and db[curSpec].gear == gearName then
        DoApply(curSpec, db[curSpec])
        return
    end
    for i = 1, (GetNumSpecializations() or 0) do
        if db[i] and db[i].gear == gearName then
            DoApply(i, db[i])
            return
        end
    end

    -- 어느 스펙에도 등록 안 된 세트: 장비만 교체
    if InCombatLockdown() then
        print("|cffff0000[한밤나는한방]|r 전투 중에는 장비를 바꿀 수 없어서 건너뜁니다.")
        return
    end
    C_EquipmentSet.UseEquipmentSet(id)
    ShowPopup(gearName, gearName, nil)
    VerifyGearApplied(gearName, function(ok, failedSlots)
        if not ok then ReportGearFailure(gearName, failedSlots) end
    end)
end

-- ===== 미니맵 버튼 =====
local minimapOK, minimapErr = pcall(function()
local minimapBtn = CreateFrame("Button", "HanbamMinimapButton", UIParent)
minimapBtn:SetSize(42, 42)
minimapBtn:SetFrameStrata("HIGH")
minimapBtn:SetToplevel(true)
minimapBtn:EnableMouse(true)
minimapBtn:SetMovable(true)
minimapBtn:RegisterForDrag("LeftButton")
minimapBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
minimapBtn:SetScale(SpecGearSwapDB.btnScale or 1)

local function SetMinimapButtonScale(v)
    v = tonumber(v) or 1
    if v < 0.5 then v = 0.5 end
    if v > 2.5 then v = 2.5 end
    minimapBtn:SetScale(v)
    SpecGearSwapDB.btnScale = v
end
ApplyMinimapScale = SetMinimapButtonScale

local btnIcon = minimapBtn:CreateTexture(nil, "ARTWORK")
SGSX.btnIcon = btnIcon -- /hb icondebug 에서 쓰려고 바깥에서도 보이게 함
btnIcon:SetSize(28, 28)
btnIcon:SetPoint("CENTER", 0, 1)
btnIcon:SetTexCoord(0, 1, 0, 1)

GetHeroTalentInfo = function()
    if not C_ClassTalents or not C_ClassTalents.GetActiveHeroTalentSpec then return nil, nil end
    local ok, subTreeID = pcall(C_ClassTalents.GetActiveHeroTalentSpec)
    if not ok or not subTreeID or subTreeID == 0 then return nil, nil end
    local okConfig, configID = pcall(C_ClassTalents.GetActiveConfigID)
    if not okConfig or not configID then return nil, nil end
    if not C_Traits or not C_Traits.GetSubTreeInfo then return nil, nil end
    local okInfo, subTreeInfo = pcall(C_Traits.GetSubTreeInfo, configID, subTreeID)
    if okInfo and subTreeInfo then
        return CleanHeroName(subTreeInfo.name), subTreeInfo.icon or subTreeInfo.iconElementID
    end
    return nil, nil
end


-- 숫자 fileID나 SetPortraitTexture 둘 다 이 서버에서 안 먹혀서(둘 다 실패 확인됨)
-- 확실히 존재하는 개별 스킬 아이콘 파일(문자열 경로)로 스펙별 고정 매핑
local SPEC_ICON_PATHS
SPEC_ICON_PATHS = {
    [71]  = "Interface\\Icons\\Ability_Warrior_SavageBlow",       -- 무기 전사
    [72]  = "Interface\\Icons\\Ability_Warrior_InnerRage",        -- 분노 전사
    [73]  = "Interface\\Icons\\Ability_Warrior_DefensiveStance",  -- 방어 전사
    [65]  = "Interface\\Icons\\Spell_Holy_HolyBolt",              -- 신성 성기사
    [66]  = "Interface\\Icons\\Spell_Holy_DevotionAura",          -- 보호 성기사
    [70]  = "Interface\\Icons\\Spell_Holy_AuraOfLight",           -- 징벌 성기사
    [253] = "Interface\\Icons\\Ability_Hunter_BeastTaming",       -- 야수 사냥꾼
    [254] = "Interface\\Icons\\Ability_Hunter_FocusedAim",        -- 사격 사냥꾼
    [255] = "Interface\\Icons\\Ability_Hunter_Camouflage",        -- 생존 사냥꾼
    [259] = "Interface\\Icons\\Ability_Rogue_Eviscerate",         -- 암살 도적
    [260] = "Interface\\Icons\\Inv_Sword_30",                     -- 무법 도적
    [261] = "Interface\\Icons\\Ability_Stealth",                  -- 잠행 도적
    [256] = "Interface\\Icons\\Spell_Holy_PowerWordShield",       -- 수양 사제
    [257] = "Interface\\Icons\\Spell_Holy_GuardianSpirit",        -- 신성 사제
    [258] = "Interface\\Icons\\Spell_Shadow_ShadowWordPain",      -- 암흑 사제
    [250] = "Interface\\Icons\\Spell_Deathknight_BloodPresence",  -- 혈기 죽음의기사
    [251] = "Interface\\Icons\\Spell_Deathknight_FrostPresence",  -- 냉기 죽음의기사
    [252] = "Interface\\Icons\\Spell_Deathknight_UnholyPresence", -- 부정 죽음의기사
    [262] = "Interface\\Icons\\Spell_Nature_Lightning",           -- 정기 주술사
    [263] = "Interface\\Icons\\Spell_Shaman_ImprovedStormstrike", -- 고양 주술사
    [264] = "Interface\\Icons\\Spell_Nature_MagicImmunity",       -- 복원 주술사
    [62]  = "Interface\\Icons\\Spell_Holy_MagicalSentry",         -- 비전 마법사
    [63]  = "Interface\\Icons\\Spell_Fire_FireBolt02",            -- 화염 마법사
    [64]  = "Interface\\Icons\\Spell_Frost_FrostBolt02",          -- 냉기 마법사
    [265] = "Interface\\Icons\\Spell_Shadow_DeathCoil",           -- 고통 흑마법사
    [266] = "Interface\\Icons\\Spell_Shadow_Metamorphosis",       -- 악마 흑마법사
    [267] = "Interface\\Icons\\Spell_Shadow_RainOfFire",          -- 파괴 흑마법사
    [268] = "Interface\\Icons\\Ability_Monk_ExplodingKeg",        -- 양조 수도사
    [269] = "Interface\\Icons\\Ability_Monk_TigerPalm",           -- 풍운 수도사
    [270] = "Interface\\Icons\\Spell_Monk_SoothingMist",          -- 운무 수도사
    [102] = "Interface\\Icons\\Spell_Nature_StarFall",            -- 조화 드루이드
    [103] = "Interface\\Icons\\Ability_Druid_CatForm",            -- 야수 드루이드
    [104] = "Interface\\Icons\\Ability_Racial_BearForm",          -- 수호 드루이드
    [105] = "Interface\\Icons\\Spell_Nature_HealingTouch",        -- 회복 드루이드
    [577] = "Interface\\Icons\\Ability_DemonHunter_SpecDPS",      -- 파괴 악마사냥꾼
    [581] = "Interface\\Icons\\Ability_DemonHunter_SpecTank",     -- 복수 악마사냥꾼
    [1467] = "Interface\\Icons\\ClassIcon_Evoker",                -- 황폐 기원사
    [1468] = "Interface\\Icons\\ClassIcon_Evoker",                -- 보존 기원사
    [1473] = "Interface\\Icons\\ClassIcon_Evoker",                -- 증강 기원사
}
SGSX.SPEC_ICON_PATHS = SPEC_ICON_PATHS -- 등록 현황 창 등 다른 블록에서도 쓰려고 바깥에서도 보이게 함

-- 영웅특성도 숫자 fileID라 이 서버에서 안 그려짐 -> 이름으로 확실히 존재하는 아이콘에 수동 매핑.
-- inv_herotalent_* 는 블리자드가 영웅특성 전용으로 만든 진짜 아이콘 파일명(문자열)이라 숫자 ID보다 신뢰도 높음.
-- 그래도 이 서버 특유의 표기 차이(스펙명 등)가 있었던 적이 있어서 100% 보장은 아님 - 안 맞으면 알려주면 바로 수정.
HERO_TALENT_ICON_PATHS = {
    -- 전사
    ["거인"] = "Interface\\Icons\\inv_herotalent_colossus",
    -- 죽음의 기사
    ["죽음의 인도자"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\죽음의 인도자.png",
    -- 성기사
    ["태양의 전령"] = "Interface\\Icons\\inv_herotalent_heraldofthesun",
    ["기사단장"] = "Interface\\Icons\\inv_herotalent_templar",
    -- 악마사냥꾼
    ["지옥황폐화자"] = "Interface\\Icons\\inv_herotalent_felscarred",
    -- 도적
    ["어둠추적자"] = "Interface\\Icons\\inv_herotalent_deathstalker",
    -- 수도사
    ["조화의 명수"] = "Interface\\Icons\\inv_herotalent_masterofharmony",
    ["천상의 인도자"] = "Interface\\Icons\\inv_herotalent_conduitofthecelestials",
    ["천신의 대변자"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\천신의 대변자.png",
    -- 사냥꾼
    ["어둠 순찰자"] = "Interface\\Icons\\inv_herotalent_darkranger",
    ["순찰대장"] = "Interface\\Icons\\inv_herotalent_packleader",
    -- 주술사
    ["폭풍요술사"] = "Interface\\Icons\\inv_herotalent_stormbringer",
    ["선조"] = "Interface\\Icons\\inv_herotalent_farseer",
    -- 드루이드
    ["정령의 수호자"] = "Interface\\Icons\\inv_herotalent_keeperofthegrove",
    ["야생추적자"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\야생추적자.png",
    -- 마법사
    ["태양격노"] = "Interface\\Icons\\inv_herotalent_sunfury",
    ["비전술사"] = "Interface\\Icons\\inv_herotalent_spellslinger",
    -- 흑마법사
    -- 사제
    ["신의 권능"] = "Interface\\Icons\\inv_herotalent_oracle",
    -- 기원사
    ["해방된 자"] = "Interface\\Icons\\inv_herotalent_flameshaper",


    -- 직접 캡처한 아이콘(이 서버 표기 그대로 파일명 지음) - 이름 매칭 신뢰도 제일 높음
    ["거신"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\거신.png",
    ["공허술사"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\공허술사.png",
    ["기만자"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\기만자.png",
    ["기사단"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\기사단.png",
    ["무리의 지도자"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\무리의 지도자.png",
    ["발톱의 드루이드"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\발톱의 드루이드.png",
    ["불꽃형성자"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\불꽃형성자.png",
    ["비늘사령관"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\비늘사령관.png",
    ["빛의 대장장이"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\빛의 대장장이.png",
    ["산레인"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\산레인.png",
    ["산왕"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\산왕.png",
    ["서리불꽃"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\서리불꽃.png",
    ["선견자"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\선견자.png",
    ["성난태양"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\성난태양.png",
    ["숲의 수호자"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\숲의 수호자.png",
    ["시간 감시자"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\시간 감시자.png",
    ["악마학자"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\악마학자.png",
    ["알드라치 파괴자"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\알드라치 파괴자.png",
    ["어둠순찰자"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\어둠순찰자.png",
    ["엘룬의 대행자"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\엘룬의 대행자.png",
    ["영혼 수확자"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\영혼 수확자.png",
    ["예언자"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\예언자.png",
    ["운명결속자"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\운명결속.png",
    ["음영파"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\음영파.png",
    ["종말의 기수"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\종말의 기수.png",
    ["주문술사"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\주문술사.png",
    ["죽음추적자"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\죽음추적자.png",
    ["지옥상흔"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\지옥상흔.png",
    ["집정관"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\집정관.png",
    ["천신합일"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\천신의 대변자.png", -- 같은 영웅특성의 다른 표기, 같은 이미지 사용
    ["태양의 사자"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\태양의 사자.png",
    ["토템술사"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\토템술사.png",
    ["파수꾼"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\파수꾼.png",
    ["폭풍인도자"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\폭풍인도자.png",
    ["학살자"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\학살자.png",
    ["지옥소환사"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\지옥소환사.png",
    ["조화의 종사"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\조화의 종사.png",
    -- 한밤(12.0)에서 추가된 악마사냥꾼 영웅특성: 궤멸자는 포식/복수, 공허상흔(구 지옥상흔)은 포식/파멸이 선택 가능
    ["궤멸자"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\궤멸자.png",
    ["공허상흔"] = "Interface\\AddOns\\HanbamNaneunHanbang\\icons\\공허상흔.png",
}

ResolveHeroIcon = function(heroName, rawIcon)
    heroName = CleanHeroName(heroName)
    if heroName and HERO_TALENT_ICON_PATHS[heroName] then
        return HERO_TALENT_ICON_PATHS[heroName]
    end
    if IsUsableIconPath(rawIcon) then
        return rawIcon
    end
    return nil
end

local btnBorder = minimapBtn:CreateTexture(nil, "BACKGROUND")
btnBorder:SetSize(32, 32)
btnBorder:SetPoint("CENTER", btnIcon, "CENTER", 0, 0)
btnBorder:SetTexture("Interface\\Common\\WhiteIconFrame")
btnIcon:SetDrawLayer("ARTWORK", 1)

-- 영웅특성 아이콘: infoPanel(별도 자식 프레임) 밑에 넣었더니 안 그려지는 경우가 있어서,
-- 확실히 잘 그려지는 메인 아이콘(btnIcon)이랑 똑같이 minimapBtn 바로 밑에 직접 붙임
local heroStackBorder = minimapBtn:CreateTexture(nil, "BACKGROUND")
heroStackBorder:SetSize(28, 28)
heroStackBorder:SetPoint("TOP", minimapBtn, "BOTTOM", 0, -20)
heroStackBorder:SetTexture("Interface\\Common\\WhiteIconFrame")
heroStackBorder:Hide()

local heroStackIcon = minimapBtn:CreateTexture(nil, "ARTWORK")
heroStackIcon:SetSize(24, 24)
heroStackIcon:SetPoint("CENTER", heroStackBorder, "CENTER", 0, 0)
heroStackIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
heroStackIcon:SetDrawLayer("ARTWORK", 1)
heroStackIcon:Hide()

-- 세로형 정보 패널: 스펙명 텍스트 -> 영웅특성명 텍스트 (아이콘은 위에서 minimapBtn에 직접 붙임)
local infoPanel = CreateFrame("Frame", nil, minimapBtn)
infoPanel:SetSize(110, 62)
infoPanel:SetPoint("TOP", minimapBtn, "BOTTOM", 0, -2)

local infoFontPath = select(1, GameFontNormal:GetFont())

local specStackLabel = infoPanel:CreateFontString(nil, "OVERLAY")
specStackLabel:SetFont(infoFontPath, 12, "OUTLINE")
specStackLabel:SetPoint("TOP", infoPanel, "TOP", 0, 0)
specStackLabel:SetTextColor(1, 0.82, 0)

local heroStackLabel = infoPanel:CreateFontString(nil, "OVERLAY")
heroStackLabel:SetFont(infoFontPath, 12, "OUTLINE")
heroStackLabel:SetPoint("TOP", heroStackBorder, "BOTTOM", 0, -2)
heroStackLabel:SetTextColor(0.4, 0.8, 1)
heroStackLabel:Hide()


-- 정보 배치: 세로(기본) = 버튼 아래로 [스펙이름] -> [영웅특성 아이콘] -> [영웅특성 이름]
--             가로        = 버튼 오른쪽으로 한 줄 [스펙이름] [영웅특성 아이콘] [영웅특성 이름]
-- (설정창의 "정보를 가로로 표시" 체크박스, SpecGearSwapDB.infoHorizontal)
local function ApplyInfoLayout()
    specStackLabel:ClearAllPoints()
    heroStackBorder:ClearAllPoints()
    heroStackLabel:ClearAllPoints()
    if SpecGearSwapDB.infoHorizontal == true then
        specStackLabel:SetPoint("LEFT", minimapBtn, "RIGHT", 4, 0)
        heroStackBorder:SetPoint("LEFT", specStackLabel, "RIGHT", 10, 0)
        heroStackLabel:SetPoint("LEFT", heroStackBorder, "RIGHT", 4, 0)
    else
        specStackLabel:SetPoint("TOP", infoPanel, "TOP", 0, 0)
        heroStackBorder:SetPoint("TOP", minimapBtn, "BOTTOM", 0, -20)
        heroStackLabel:SetPoint("TOP", heroStackBorder, "BOTTOM", 0, -2)
    end
end

-- 스펙/영웅특성 이름 길이는 제각각이라, 정해둔 최대 폭을 넘으면 글자 크기를 줄여서(최소 9) 맞춤.
-- 짧으면 기본 크기(12)로 되돌림. 이름이 바뀔 때마다 다시 계산하므로 항상 자동으로 맞음.
local function FitLabel(fs, maxWidth, baseSize, minSize)
    local size = baseSize
    fs:SetFont(infoFontPath, size, "OUTLINE")
    while size > minSize and (fs:GetStringWidth() or 0) > maxWidth do
        size = size - 1
        fs:SetFont(infoFontPath, size, "OUTLINE")
    end
end

local function UpdateButtonIcon()
    local ok = pcall(function()
        ApplyInfoLayout()
        local specIndex = GetSpecialization()
        local iconPath = "Interface\\Icons\\INV_Chest_Chain"
        local sName, heroName, heroIcon

        if specIndex then
            local specID, specNameVal, _, specIcon = GetSpecializationInfo(specIndex)
            sName = specNameVal
            iconPath = specIcon or (specID and SPEC_ICON_PATHS[specID]) or iconPath
            heroName, heroIcon = GetHeroTalentInfo()
        end

        btnIcon:SetTexture(iconPath)
        specStackLabel:SetText(sName or "-")
        FitLabel(specStackLabel, 90, 12, 9)

        if heroName then
            heroStackLabel:SetText(heroName)
            FitLabel(heroStackLabel, 120, 12, 9)
            heroStackLabel:Show()
            -- 뭐라도 항상 보이게: 일단 스펙 아이콘(확실히 나오는 것)을 깔아두고,
            -- 이름 매칭에 성공하면 그걸로 덮어씀. 실패해도 최소한 빈칸은 안 남음.
            heroStackIcon:SetTexture(iconPath)
            heroStackIcon:Show()
            heroStackBorder:Show()
            local resolvedIcon = ResolveHeroIcon(heroName, heroIcon)
            if resolvedIcon then
                heroStackIcon:SetTexture(resolvedIcon)
            end
        else
            heroStackLabel:Hide()
            heroStackIcon:Hide()
            heroStackBorder:Hide()
        end
    end)
    if not ok then
        btnIcon:SetTexture("Interface\\Icons\\INV_Chest_Chain")
        heroStackIcon:Hide()
        heroStackBorder:Hide()
        heroStackLabel:Hide()
    end
end
UpdateButtonIcon()
UpdateMinimapDisplay = UpdateButtonIcon

local iconUpdater = CreateFrame("Frame")
iconUpdater:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
iconUpdater:RegisterEvent("PLAYER_ENTERING_WORLD")
iconUpdater:SetScript("OnEvent", function(self, event, unit)
    if event == "PLAYER_SPECIALIZATION_CHANGED" and unit ~= "player" then return end
    UpdateButtonIcon()
end)

local HideAllMenus -- 미니맵 버튼 숨길 때 열려있는 메뉴도 같이 닫기용 (아래서 실제 함수 대입)

local function SaveButtonPosition()
    local point, _, relPoint, x, y = minimapBtn:GetPoint()
    SpecGearSwapDB.btnPoint = point
    SpecGearSwapDB.btnRelPoint = relPoint
    SpecGearSwapDB.btnX = x
    SpecGearSwapDB.btnY = y
end

local function LoadButtonPosition()
    minimapBtn:ClearAllPoints()
    if SpecGearSwapDB.btnPoint then
        minimapBtn:SetPoint(SpecGearSwapDB.btnPoint, UIParent, SpecGearSwapDB.btnRelPoint or SpecGearSwapDB.btnPoint, SpecGearSwapDB.btnX or 0, SpecGearSwapDB.btnY or 0)
    else
        minimapBtn:SetPoint("TOPRIGHT", Minimap, "TOPRIGHT", -10, -10)
    end
end
LoadButtonPosition()

local function ApplyLockVisual()
    if SpecGearSwapDB.locked then
        minimapBtn:SetAlpha(0.5)
    else
        minimapBtn:SetAlpha(1)
    end
end

local function ToggleLock()
    SpecGearSwapDB.locked = not SpecGearSwapDB.locked
    ApplyLockVisual()
    if SpecGearSwapDB.locked then
        print("|cff00ff00[한밤나는한방]|r 미니맵 버튼 위치 잠금 (Ctrl+클릭으로 해제)")
    else
        print("|cff00ff00[한밤나는한방]|r 미니맵 버튼 위치 잠금 해제")
    end
end
ApplyLockVisual()

-- SavedVariables는 이 파일이 실행된 "뒤에" 로드되기 때문에(ADDON_LOADED 시점부터 사용 가능),
-- 파일 실행 시점에 읽은 위치/크기/잠금 값은 비어있는 값임. 로그인 후 진짜 저장값으로 다시 적용하는 함수.
ReloadSavedSettings = function()
    SetMinimapButtonScale(SpecGearSwapDB.btnScale or 1)
    LoadButtonPosition()
    ApplyLockVisual()
end

-- 다른 애드온들처럼: 미니맵이 숨겨지거나, 특성창/전체지도 등 전체화면 UI가 열리면 같이 숨김
local fullscreenFrameNames = {
    "WorldMapFrame",
    "ClassTalentFrame",       -- 특성(재능) 창
    "PlayerSpellsFrame",
    "CharacterFrame",
    "SpellBookFrame",
    "CollectionsJournal",
    "EncounterJournal",
    "GuildFrame",
    "PVEFrame",
}

local function ShouldMinimapBtnBeHidden()
    if Minimap and not Minimap:IsShown() then return true end
    for _, name in ipairs(fullscreenFrameNames) do
        local f = _G[name]
        if f and f:IsShown() then
            return true
        end
    end
    return false
end

local function HideMinimapBtnAndMenus()
    minimapBtn:Hide()
    if HideAllMenus then HideAllMenus() end
end

local hookedFrames = {}
local function TryHookFrame(name)
    if hookedFrames[name] then return end
    local f = _G[name]
    if f then
        f:HookScript("OnShow", HideMinimapBtnAndMenus)
        f:HookScript("OnHide", function()
            if not ShouldMinimapBtnBeHidden() then minimapBtn:Show() end
        end)
        hookedFrames[name] = true
    end
end

for _, name in ipairs(fullscreenFrameNames) do
    TryHookFrame(name)
end
if Minimap then
    Minimap:HookScript("OnHide", HideMinimapBtnAndMenus)
    Minimap:HookScript("OnShow", function()
        if not ShouldMinimapBtnBeHidden() then minimapBtn:Show() end
    end)
end

-- 늦게 로드되는 창(주문서 등)은 로드되는 시점에 다시 훅 시도
local sgsFrameLoader = CreateFrame("Frame")
sgsFrameLoader:RegisterEvent("ADDON_LOADED")
sgsFrameLoader:SetScript("OnEvent", function()
    for _, name in ipairs(fullscreenFrameNames) do
        TryHookFrame(name)
    end
end)

minimapBtn:SetScript("OnDragStart", function(self)
    if SpecGearSwapDB.locked then return end
    self.isDragging = true
    self:StartMoving()
end)
minimapBtn:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    SaveButtonPosition()
    -- 클릭으로 오인되지 않도록 살짝 지연 후 해제
    C_Timer.After(0.05, function() self.isDragging = false end)
end)

minimapBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("한밤나는한방")
    GameTooltip:AddLine("좌클릭: 등록된 스펙 빠른 적용", 1, 1, 1)
    GameTooltip:AddLine("Shift+좌클릭: 설정창 열기", 1, 1, 1)
    GameTooltip:AddLine("우클릭: 현재 장비를 '스펙이름' 세트로 저장 + 스펙에 등록", 1, 1, 1)
    GameTooltip:AddLine("Ctrl+클릭: 위치 잠금/해제", 1, 1, 1)
    GameTooltip:AddLine("드래그: 위치 이동", 1, 1, 1)

    local specIndex = GetSpecialization()
    if specIndex then
        local db = GetDB()
        local info = db[specIndex]
        local specName = select(2, GetSpecializationInfo(specIndex))
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("현재 스펙: " .. (specName or "?"), 1, 0.82, 0)

        local curHeroName, curHeroIcon = GetHeroTalentInfo()
        if curHeroName then
            local resolved = ResolveHeroIcon(curHeroName, curHeroIcon)
            local iconTag = resolved and ("|T" .. resolved .. ":18:18:0:-1|t ") or ""
            GameTooltip:AddLine("현재 영웅특성: " .. iconTag .. curHeroName, 1, 0.82, 0)
        end

        if info then
            GameTooltip:AddLine("등록된 장비: " .. (info.gear or "-"), 1, 1, 1)
            GameTooltip:AddLine("등록된 특성: " .. (info.talentName or "-"), 1, 1, 1)
            if info.heroName then
                local resolved = ResolveHeroIcon(info.heroName, info.heroIcon)
                local iconTag = resolved and ("|T" .. resolved .. ":18:18:0:-1|t ") or ""
                GameTooltip:AddLine("등록된 영웅특성: " .. iconTag .. info.heroName, 1, 1, 1)
            end
        else
            GameTooltip:AddLine("등록된 정보 없음", 0.7, 0.7, 0.7)
        end
    end
    GameTooltip:Show()
end)
minimapBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- 우클릭 기본 동작: 현재 스펙 이름(예: 보호, 양조)과 같은 이름의 장비세트에 현재 장비를 저장하고 등록.
--   - 같은 이름의 세트가 이미 있으면 그 세트를 현재 장비로 갱신
--   - 없으면 스펙 아이콘으로 그 이름의 세트를 새로 만듦
-- (예전엔 "지금 입은 장비와 일치하는 아무 기존 세트"에 저장해서 엉뚱한 세트(예: 포식->파멸)에 묶였음)
local function SaveSpecNamedSetAndRegister()
    if InCombatLockdown() then
        print("|cffff0000[한밤나는한방]|r 전투 중에는 장비세트를 저장할 수 없습니다.")
        return
    end
    local specIndex = GetSpecialization()
    local _, specName, _, specIcon
    if specIndex then
        _, specName, _, specIcon = GetSpecializationInfo(specIndex)
    end
    if not specName then
        print("|cffff0000[한밤나는한방]|r 스펙 확인 불가")
        return
    end

    local existingID = C_EquipmentSet.GetEquipmentSetID(specName)
    if existingID then
        C_EquipmentSet.SaveEquipmentSet(existingID)
        print(("|cff00ff00[한밤나는한방]|r 장비세트 '%s' 를 현재 장비로 갱신했습니다."):format(specName))
    else
        C_EquipmentSet.CreateEquipmentSet(specName, specIcon and tostring(specIcon) or nil)
        print(("|cff00ff00[한밤나는한방]|r 장비세트 '%s' 를 새로 만들어 저장했습니다."):format(specName))
        -- 생성이 실제로 반영됐는지 잠시 뒤 확인 (세트 수 제한 등으로 실패하면 알려줌)
        C_Timer.After(1.0, function()
            if not C_EquipmentSet.GetEquipmentSetID(specName) then
                print(("|cffff0000[한밤나는한방]|r 장비세트 '%s' 생성에 실패했습니다. (장비세트 개수 한도 확인)"):format(specName))
            end
        end)
    end
    RegisterCurrent(specName)
end

-- 등록된 스펙 목록으로 빠른 적용 메뉴 (좌클릭)
local quickMenuFrame = CreateFrame("Frame", "HanbamQuickMenuFrame", UIParent)
quickMenuFrame:SetFrameStrata("DIALOG")
quickMenuFrame:Hide()
local quickMenuBg = quickMenuFrame:CreateTexture(nil, "BACKGROUND")
quickMenuBg:SetAllPoints()
quickMenuBg:SetColorTexture(0, 0, 0, 0.9)
quickMenuFrame.buttons = {}

local function HideQuickMenu()
    quickMenuFrame:Hide()
end
HideAllMenus = function()
    HideQuickMenu()
end

local function ShowQuickApplyMenu(self)
    local db = GetDB()
    local entries = {}
    for specIndex, info in pairs(db) do
        if info.gear then
            table.insert(entries, { specIndex = specIndex, info = info })
        end
    end
    if #entries == 0 then
        print("|cffff0000[한밤나는한방]|r 등록된 스펙이 없습니다.")
        return
    end
    table.sort(entries, function(a, b) return a.specIndex < b.specIndex end)

    if quickMenuFrame:IsShown() then
        HideQuickMenu()
        return
    end

    local fontPath = select(1, GameFontNormal:GetFont())
    local prev
    for i, entry in ipairs(entries) do
        local specID, specName, _, specIcon = GetSpecializationInfo(entry.specIndex)
        specName = specName or "?"
        local label = ("%s (%s)"):format(specName, entry.info.gear)
        local iconPath = specIcon or (specID and SPEC_ICON_PATHS[specID]) or "Interface\\Icons\\INV_Misc_QuestionMark"
        local btn = quickMenuFrame.buttons[i]
        if not btn then
            btn = CreateFrame("Button", nil, quickMenuFrame)
            btn:SetSize(220, 24)
            local icon = btn:CreateTexture(nil, "ARTWORK")
            icon:SetSize(18, 18)
            icon:SetPoint("LEFT", 3, 0)
            local fs = btn:CreateFontString(nil, "OVERLAY")
            fs:SetFont(fontPath, 14)
            fs:SetPoint("LEFT", 26, 0)
            fs:SetJustifyH("LEFT")
            local hl = btn:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(1, 1, 1, 0.2)
            btn.text = fs
            btn.icon = icon
            quickMenuFrame.buttons[i] = btn
        end
        btn.text:SetText(label)
        btn.icon:SetTexture(iconPath)
        btn:SetScript("OnClick", function()
            SetSpecializationCompat(entry.specIndex)
            TriggerApplyForSpec("메뉴클릭", entry.specIndex)
            HideQuickMenu()
        end)
        btn:ClearAllPoints()
        if prev then
            btn:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, 0)
        else
            btn:SetPoint("TOPLEFT", quickMenuFrame, "TOPLEFT", 0, 0)
        end
        btn:Show()
        prev = btn
    end
    for i = #entries + 1, #quickMenuFrame.buttons do
        quickMenuFrame.buttons[i]:Hide()
    end

    quickMenuFrame:SetSize(220, #entries * 24)
    quickMenuFrame:ClearAllPoints()
    quickMenuFrame:SetPoint("TOPRIGHT", self, "BOTTOMLEFT", 0, 0)
    quickMenuFrame:Show()
end

minimapBtn:SetScript("OnClick", function(self, button)
    if self.isDragging then return end
    if IsControlKeyDown() then
        ToggleLock()
        return
    end
    if button == "LeftButton" then
        if IsShiftKeyDown() then
            SlashCmdList["HANBAM"]("options") -- Shift+좌클릭: 설정창 (한 번 더 누르면 닫힘)
            return
        end
        ShowQuickApplyMenu(self)
    else
        SaveSpecNamedSetAndRegister() -- 우클릭: 현재 스펙 이름의 장비세트에 저장 + 등록
    end
end)
end) -- pcall 끝
if not minimapOK then
    print("|cffff0000[한밤나는한방]|r 미니맵 버튼 생성 실패: " .. tostring(minimapErr))
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(self, event, unit)
    if event ~= "PLAYER_SPECIALIZATION_CHANGED" then
        -- 로그인/지역이동/구렁 입장 등 로딩 화면: 기준 스펙만 갱신하고 아무것도 안 함
        local cur = GetSpecialization()
        if cur then sgsLastSpec = cur end
        return
    end
    if unit ~= "player" then return end

    local cur = GetSpecialization()
    if not cur then return end
    if sgsLastSpec == nil then sgsLastSpec = cur return end -- 첫 관측은 기준값으로만 저장
    -- 스펙이 실제로 안 바뀐 이벤트(지역이동/구렁 입장 때 뜨는 가짜 이벤트, 같은 전환의 중복 이벤트)는 무시
    if cur == sgsLastSpec then return end
    sgsLastSpec = cur

    -- 우리 LoadConfig가 쏜 메아리 이벤트면 무시. 단, 그 사이에 스펙이 다른 걸로 바뀌었으면
    -- 메아리가 아니라 사용자가 진짜로 또 바꾼 것이므로 절대 씹지 않음
    if GetTime() < sgsSuppressEventsUntil and cur == sgsSuppressExpectedSpec then return end
    TriggerApplyForSpec("이벤트")
end)

-- ===== 등록 현황 GUI 창 =====
local ShowStatusWindow
local statusOK, statusErr = pcall(function()
local statusFrame = CreateFrame("Frame", "HanbamStatusFrame", UIParent)
statusFrame:SetSize(400, 200)
statusFrame:SetPoint("CENTER")
statusFrame:SetFrameStrata("DIALOG")
statusFrame:SetMovable(true)
statusFrame:EnableMouse(true)
statusFrame:RegisterForDrag("LeftButton")
statusFrame:SetScript("OnDragStart", statusFrame.StartMoving)
statusFrame:SetScript("OnDragStop", statusFrame.StopMovingOrSizing)
statusFrame:Hide()

local statusBg = statusFrame:CreateTexture(nil, "BACKGROUND")
statusBg:SetAllPoints()
statusBg:SetColorTexture(0.05, 0.05, 0.05, 0.95)

local statusTitleBg = statusFrame:CreateTexture(nil, "ARTWORK")
statusTitleBg:SetPoint("TOPLEFT")
statusTitleBg:SetPoint("TOPRIGHT")
statusTitleBg:SetHeight(28)
statusTitleBg:SetColorTexture(0.15, 0.12, 0.02, 0.95)

do
    local fontPath = select(1, GameFontNormal:GetFont())
    local statusTitle = statusFrame:CreateFontString(nil, "OVERLAY")
    statusTitle:SetFont(fontPath, 16, "OUTLINE")
    statusTitle:SetPoint("TOP", statusTitleBg, "TOP", 0, -6)
    statusTitle:SetTextColor(1, 0.82, 0)
    statusTitle:SetText("한밤나는한방 등록 현황")
end

local statusClose = CreateFrame("Button", nil, statusFrame, "UIPanelCloseButton")
statusClose:SetPoint("TOPRIGHT", 0, 0)
statusClose:SetScript("OnClick", function() statusFrame:Hide() end)

statusFrame.rows = {}

local function ShowStatusWindowImpl()
    local db = GetDB()
    local fontPath = select(1, GameFontNormal:GetFont())
    local numSpecs = GetNumSpecializations() or 0
    local curSpec = GetSpecialization()

    for i = 1, #statusFrame.rows do
        statusFrame.rows[i]:Hide()
    end

    local y = -36
    local rowCount = 0
    for i = 1, numSpecs do
        local specID, specNameRaw, _, specIconRaw = GetSpecializationInfo(i)
        local specName = specNameRaw or ("스펙 " .. i)
        local specIconPath = specIconRaw or (specID and (SGSX.SPEC_ICON_PATHS or {})[specID])
        local info = db[i]

        rowCount = rowCount + 1
        local row = statusFrame.rows[rowCount]
        if not row then
            row = statusFrame:CreateFontString(nil, "OVERLAY")
            row:SetFont(fontPath, 13)
            row:SetPoint("TOPLEFT", 14, 0)
            row:SetJustifyH("LEFT")
            row:SetWidth(372)
            statusFrame.rows[rowCount] = row
        end

        -- 스펙 아이콘 + 영웅특성 아이콘 (등록되어 있으면)을 이름 앞에 나란히 표시
        local iconTag = ""
        if specIconPath then
            iconTag = iconTag .. ("|T" .. specIconPath .. ":20:20:0:-1|t ")
        end
        if info then
            local resolved = ResolveHeroIcon(info.heroName, info.heroIcon)
            if resolved then
                iconTag = iconTag .. ("|T" .. resolved .. ":20:20:0:-1|t ")
            end
        end

        local line
        if info then
            line = ("%s|cffffd100%s%s|r\n  장비: %s   특성: %s%s%s"):format(
                iconTag,
                specName,
                (i == curSpec) and " |cff00ff00(현재)|r" or "",
                info.gear or "-",
                info.talentName or "-",
                info.heroName and ("  |cff66ccff(영웅특성: " .. info.heroName .. ")|r") or "",
                info.pvpTalent and "  |cff33ccffPvP특성 포함|r" or "")
        else
            line = ("%s|cffffd100%s%s|r\n  |cff888888등록된 정보 없음|r"):format(
                iconTag,
                specName,
                (i == curSpec) and " |cff00ff00(현재)|r" or "")
        end
        row:SetText(line)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 14, y)
        row:Show()
        y = y - 44
    end
    for i = rowCount + 1, #statusFrame.rows do
        statusFrame.rows[i]:Hide()
    end

    statusFrame:SetHeight(math.max(80, -y + 16))
    statusFrame:Show()
end
ShowStatusWindow = ShowStatusWindowImpl
end) -- pcall 끝
if not statusOK then
    print("|cffff0000[한밤나는한방]|r 현황 창 생성 실패: " .. tostring(statusErr))
end

-- ===== FPS/핑 표시, 길드원 접속 표시: 서로 완전히 독립된 두 프레임 =====
-- 각각 설정창에서 따로 ON/OFF 하고, 위치(Shift+드래그)도 따로 저장됨.
-- 꺼져 있으면 그 프레임의 타이머/이벤트 등록이 전혀 없어서 부하가 없음.

-- 공통: 드래그 이동 가능한 글자 프레임 만들기 (Shift를 누른 채로만 이동 = 실수 방지)
local function CreateInfoFrame(frameName, posKey)
    local fontPath = select(1, GameFontNormal:GetFont())
    local fr = CreateFrame("Frame", frameName, UIParent)
    fr:SetFrameStrata("HIGH")
    fr:SetSize(200, 22)
    fr:SetMovable(true)
    fr:SetClampedToScreen(true)
    fr:EnableMouse(true)
    fr:RegisterForDrag("LeftButton")
    fr.text = fr:CreateFontString(nil, "OVERLAY")
    fr.text:SetFont(fontPath, 14, "OUTLINE")
    fr.text:SetPoint("CENTER", 0, 0)
    fr:SetScript("OnDragStart", function(self)
        if IsShiftKeyDown() then self:StartMoving() end
    end)
    fr:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        SpecGearSwapDB[posKey] = { point = point, relPoint = relPoint, x = x, y = y }
    end)
    return fr
end

-- 저장된 위치로 배치 (없으면 화면 위쪽 가운데에서 defY 만큼 아래)
local function PlaceInfoFrame(fr, posKey, defY)
    local pos = SpecGearSwapDB[posKey]
    fr:ClearAllPoints()
    if pos and pos.point then
        fr:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 0)
    else
        fr:SetPoint("TOP", UIParent, "TOP", 0, defY)
    end
end

-- 글자 길이에 맞춰 프레임 폭 자동 조정 (드래그/툴팁 영역도 같이 맞춰짐)
local function FitInfoFrame(fr)
    fr:SetWidth(math.max(40, (fr.text:GetStringWidth() or 0) + 16))
end

local function PerfColorize(text, level)
    -- level: 0=좋음(초록) 1=보통(노랑) 2=나쁨(빨강)
    local color = (level == 0 and "ff44ff44") or (level == 1 and "ffffff44") or "ffff4444"
    return "|c" .. color .. text .. "|r"
end

-- ---------- FPS / 핑 ----------
-- 핑은 로컬(홈)/서버(월드) 두 값을 "로컬(서버)ms" 형식으로 표시. 게임이 약 30초마다 갱신하는 값이라
-- 처음엔 "-"로 보이다가 곧 채워짐.
local perfFrame, perfTicker
local PlaceGuildFrame -- 길드 프레임 배치 함수(아래 길드 섹션에서 대입). FPS/핑 쪽 변화에도 길드가 따라 움직이게 하려고 미리 선언

local function PerfPingLevel(ms)
    return (ms < 100 and 0) or (ms < 200 and 1) or 2
end

-- 남은 시간을 "2일 2분", "3일 9시간 36분" 처럼 0인 단위는 빼고 표시
local function FormatDuration(sec)
    sec = math.floor(tonumber(sec) or 0)
    if sec <= 0 then return "0분" end
    local d = math.floor(sec / 86400)
    local h = math.floor((sec % 86400) / 3600)
    local m = math.floor((sec % 3600) / 60)
    local parts = {}
    if d > 0 then parts[#parts + 1] = d .. "일" end
    if h > 0 then parts[#parts + 1] = h .. "시간" end
    if m > 0 then parts[#parts + 1] = m .. "분" end
    if #parts == 0 then return "1분 미만" end
    return table.concat(parts, " ")
end

-- 주간 새로고침: 매주 월요일 17:00 KST (= 월요일 08:00 UTC) 기준으로 직접 계산
-- 바꾸려면 아래 두 값만 수정 (요일: 월=0 ... 일=6, KST는 UTC+9)
local WEEKLY_RESET_DOW  = 0
local WEEKLY_RESET_HOUR = 17
local function SecondsUntilWeeklyReset()
    local now = (GetServerTime and GetServerTime()) or time()
    -- 1970-01-01(목) 00:00 UTC 기준: 월요일 00:00 UTC = 4일 뒤
    local anchor = (4 + WEEKLY_RESET_DOW) * 86400 + (WEEKLY_RESET_HOUR - 9) * 3600
    local week = 7 * 86400
    local elapsed = (now - anchor) % week
    return week - elapsed
end

-- 서버 시간 "6:23 AM"
local function ServerTimeText()
    if not GetGameTime then return "-" end
    local h, m = GetGameTime()
    h, m = h or 0, m or 0
    local h12 = h % 12
    if h12 == 0 then h12 = 12 end
    return ("%d:%02d %s"):format(h12, m, h >= 12 and "PM" or "AM")
end

-- 귀속된(잠긴/연장된) 던전·레이드 목록
local function CollectLockouts()
    local list = {}
    if not GetNumSavedInstances or not GetSavedInstanceInfo then return list end
    for i = 1, GetNumSavedInstances() do
        local name, _, reset, _, locked, extended, _, isRaid, _, diffName, numEnc, encProg = GetSavedInstanceInfo(i)
        if name and (locked or extended) then
            list[#list + 1] = { name = name, reset = reset or 0, diff = diffName, extended = extended, isRaid = isRaid, total = numEnc, progress = encProg }
        end
    end
    return list
end

-- FPS/핑 위에 마우스를 올렸을 때: 서버 시간, 새로고침, 금고/쐐기 진행, 던전 귀속 정보
local function ShowPerfTooltip(owner)
    local S = SpecGearSwapDB
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOM")
    GameTooltip:ClearLines()
    GameTooltip:AddDoubleLine("서버 시간", ServerTimeText(), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine("주간 새로고침", FormatDuration(SecondsUntilWeeklyReset()), 1, 1, 1, 1, 1, 1)
    if S.tipDaily ~= false then
        GameTooltip:AddDoubleLine("일일 새로고침", FormatDuration(SGSX.SecondsUntilDailyReset()), 1, 1, 1, 1, 1, 1)
    end

    -- 이번 주 진행: 위대한 금고 슬롯 / 쐐기 기록
    local lines = {}
    if S.tipVault ~= false then
        local ok, vault = pcall(SGSX.VaultInfoC)
        if ok and vault then
            for _, v in ipairs(vault) do
                local col = (v.done >= v.total) and "|cff55ff55" or ((v.done > 0) and "|cffffd100" or "|cffaaaaaa")
                local right = col .. v.done .. "/" .. v.total .. "|r"
                if v.nextText then right = right .. " |cff999999(다음 " .. v.nextText .. ")|r" end
                lines[#lines + 1] = { "금고 · " .. v.label, right }
            end
        end
    end
    if S.tipMplus ~= false then
        local ok, cnt, best = pcall(SGSX.MplusThisWeekC)
        if ok and cnt then
            lines[#lines + 1] = { "이번 주 쐐기", (cnt > 0) and (cnt .. "회 완료 · 최고 +" .. best) or "|cffaaaaaa기록 없음|r" }
        end
    end
    if #lines > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("이번 주 진행", 1, 0.82, 0)
        for _, l in ipairs(lines) do GameTooltip:AddDoubleLine(l[1], l[2], 1, 1, 1, 1, 1, 1) end
    end
    if S.tipVault ~= false and SGSX.HasUnclaimedVaultC() then
        GameTooltip:AddLine("받지 않은 금고 보상이 있습니다", 1, 0.5, 0.2)
    end

    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("던전 귀속 정보", 1, 0.82, 0)
    local list = CollectLockouts()
    if #list == 0 then
        GameTooltip:AddLine("귀속된 던전이 없습니다", 0.6, 0.6, 0.6)
    else
        for _, e in ipairs(list) do
            local label = e.name .. ((e.diff and e.diff ~= "") and (" (" .. e.diff .. ")") or "")
            if S.tipRaidProgress ~= false and e.isRaid and (e.total or 0) > 0 then
                local pc = ((e.progress or 0) >= e.total) and "|cff55ff55" or "|cffffffff"
                label = label .. " " .. pc .. (e.progress or 0) .. "/" .. e.total .. " 처치|r"
            end
            GameTooltip:AddDoubleLine(label, FormatDuration(e.reset) .. (e.extended and " (연장)" or ""), 1, 0.82, 0, 1, 1, 1)
        end
    end
    GameTooltip:Show()
end

local function UpdatePerfText()
    if not perfFrame then return end
    local fps = GetFramerate and GetFramerate() or 0
    local home, world = 0, 0
    if GetNetStats then
        local _, _, h, w = GetNetStats()
        home, world = h or 0, w or 0
    end
    local fpsLevel = (fps >= 60 and 0) or (fps >= 30 and 1) or 2
    local fpsText = PerfColorize(("%d"):format(fps + 0.5), fpsLevel)

    -- 핑 표기: 기본 UI의 "278(379) ms" 와 같은 형식 = 로컬(홈) 지연(서버(월드) 지연)
    -- 한쪽 값이 아직 0이면 있는 값만 보여줌
    local pingText
    if home > 0 and world > 0 then
        pingText = PerfColorize(("%d"):format(home + 0.5), PerfPingLevel(home))
            .. "(" .. PerfColorize(("%d"):format(world + 0.5), PerfPingLevel(world)) .. ")ms"
    elseif world > 0 then
        pingText = PerfColorize(("%dms"):format(world + 0.5), PerfPingLevel(world))
    elseif home > 0 then
        pingText = PerfColorize(("%dms"):format(home + 0.5), PerfPingLevel(home))
    else
        pingText = "-"
    end
    perfFrame.text:SetText("FPS " .. fpsText .. "  |  핑 " .. pingText)
    FitInfoFrame(perfFrame)
    if perfFrame.hovering and SpecGearSwapDB.perfTooltipEnabled ~= false then ShowPerfTooltip(perfFrame) end
end

-- 저장된 설정(켜짐/꺼짐, 위치)에 맞춰 표시 상태를 맞춤. 설정 변경/로그인 때 호출.
local function ApplyPerfSettings()
    if SpecGearSwapDB.perfEnabled == true then
        if not perfFrame then
            perfFrame = CreateInfoFrame("HanbamPerfFrame", "perfPos")
            perfFrame:SetScript("OnEnter", function(self)
                self.hovering = true
                if SpecGearSwapDB.perfTooltipEnabled == false then return end
                if RequestRaidInfo then RequestRaidInfo() end -- 귀속 정보를 서버에서 최신으로 받아옴 (UPDATE_INSTANCE_INFO 때 툴팁 갱신)
                SGSX.RequestData() -- 쐐기 기록도 서버에서 새로 받아옴
                SGSX.ClearCache()
                ShowPerfTooltip(self)
            end)
            perfFrame:SetScript("OnLeave", function(self)
                self.hovering = false
                GameTooltip:Hide()
            end)
            perfFrame:SetScript("OnEvent", function(self)
                SGSX.ClearCache()
                if self.hovering and SpecGearSwapDB.perfTooltipEnabled ~= false then ShowPerfTooltip(self) end
            end)
        end
        PlaceInfoFrame(perfFrame, "perfPos", -6)
        perfFrame:RegisterEvent("UPDATE_INSTANCE_INFO")
        pcall(perfFrame.RegisterEvent, perfFrame, "WEEKLY_REWARDS_UPDATE") -- 금고 진행도가 바뀌면 툴팁 갱신
        perfFrame:Show()
        UpdatePerfText()
        if not perfTicker then
            perfTicker = C_Timer.NewTicker(1, UpdatePerfText) -- 1초마다 갱신
        end
    else
        if perfFrame then
            perfFrame:Hide()
            perfFrame:UnregisterEvent("UPDATE_INSTANCE_INFO")
            pcall(perfFrame.UnregisterEvent, perfFrame, "WEEKLY_REWARDS_UPDATE")
            perfFrame.hovering = false
        end
        if perfTicker then
            perfTicker:Cancel()
            perfTicker = nil
        end
    end
    -- FPS/핑이 켜지고 꺼지는 것에 맞춰 길드 표시 위치도 다시 잡음 (붙이기 옵션)
    if PlaceGuildFrame then PlaceGuildFrame() end
end

-- ---------- 길드원 접속 ----------
-- 접속자 수는 GUILD_ROSTER_UPDATE 때 갱신하고, 서버에 명단을 30초마다 한 번 요청함
-- (서버가 10초 이내 재요청은 알아서 무시함). 마우스를 올리면 접속자 목록 툴팁.
local guildFrame, guildTicker

local function UpdateGuildText()
    if not guildFrame then return end
    if IsInGuild and IsInGuild() then
        local _, online = GetNumGuildMembers()
        guildFrame.text:SetText("길드원접속 : " .. PerfColorize(tostring(online or 0), 0))
    else
        guildFrame.text:SetText("길드 없음")
    end
    FitInfoFrame(guildFrame)
end

local function RequestGuildRoster()
    if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() end
end

-- 길드원 접속자 목록 툴팁: 길드 이름 / 접속자수/전체 / 접속자(레벨, 이름, 지역)
local function ShowGuildTooltip(owner)
    if SpecGearSwapDB.guildEnabled ~= true or not (IsInGuild and IsInGuild()) then return end
    RequestGuildRoster()

    local total, online = GetNumGuildMembers()
    total, online = total or 0, online or 0
    local guildName = GetGuildInfo and GetGuildInfo("player") or "길드"

    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOM")
    GameTooltip:ClearLines()
    GameTooltip:AddDoubleLine(guildName or "길드", ("%d/%d"):format(online, total), 1, 0.82, 0, 1, 1, 1)

    local shown, MAXSHOW = 0, 30
    for i = 1, total do
        local name, _, _, level, _, zone, _, _, isOnline, _, classFile = GetGuildRosterInfo(i)
        if not name then break end
        if isOnline then
            if shown < MAXSHOW then
                local shortName = Ambiguate and Ambiguate(name, "guild") or name
                local c = RAID_CLASS_COLORS and classFile and RAID_CLASS_COLORS[classFile]
                local colored = (c and c.colorStr) and ("|c" .. c.colorStr .. shortName .. "|r") or shortName
                GameTooltip:AddDoubleLine(("%s %s"):format(tostring(level or "?"), colored), zone or "", 1, 1, 1, 1, 1, 1)
            end
            shown = shown + 1
        end
    end
    if shown > MAXSHOW then
        GameTooltip:AddLine(("... 외 %d명"):format(shown - MAXSHOW), 0.7, 0.7, 0.7)
    end
    GameTooltip:Show()
end

-- 길드 표시 위치: "FPS/핑 옆에 붙이기"가 켜져 있고 FPS/핑이 보이는 중이면 그 오른쪽에 자석처럼 붙음
-- (FPS/핑을 옮기면 같이 움직이고, 글자 길이가 바뀌어도 간격이 유지됨). 아니면 따로 저장한 위치.
PlaceGuildFrame = function()
    if not guildFrame then return end
    if SpecGearSwapDB.guildAttach == true and perfFrame and perfFrame:IsShown() then
        guildFrame.attached = true
        guildFrame:ClearAllPoints()
        guildFrame:SetPoint("LEFT", perfFrame, "RIGHT", 0, 0)
    else
        guildFrame.attached = false
        PlaceInfoFrame(guildFrame, "guildPos", -30) -- FPS/핑 기본 위치(-6) 바로 아래에서 시작
    end
end

local function ApplyGuildSettings()
    if SpecGearSwapDB.guildEnabled == true then
        if not guildFrame then
            guildFrame = CreateInfoFrame("HanbamGuildFrame", "guildPos")
            guildFrame:SetScript("OnEnter", function(self) ShowGuildTooltip(self) end)
            guildFrame:SetScript("OnLeave", function() GameTooltip:Hide() end)
            guildFrame:SetScript("OnEvent", function() UpdateGuildText() end) -- GUILD_ROSTER_UPDATE
            -- 붙어 있을 땐 길드를 잡고 끌어도 FPS/핑이 움직이고(길드는 그대로 따라감), 떨어져 있을 땐 길드만 움직임
            guildFrame:SetScript("OnDragStart", function(self)
                if not IsShiftKeyDown() then return end
                if self.attached and perfFrame then perfFrame:StartMoving() else self:StartMoving() end
            end)
            guildFrame:SetScript("OnDragStop", function(self)
                if self.attached and perfFrame then
                    perfFrame:StopMovingOrSizing()
                    local point, _, relPoint, x, y = perfFrame:GetPoint()
                    SpecGearSwapDB.perfPos = { point = point, relPoint = relPoint, x = x, y = y }
                else
                    self:StopMovingOrSizing()
                    local point, _, relPoint, x, y = self:GetPoint()
                    SpecGearSwapDB.guildPos = { point = point, relPoint = relPoint, x = x, y = y }
                end
            end)
        end
        PlaceGuildFrame()
        guildFrame:RegisterEvent("GUILD_ROSTER_UPDATE")
        RequestGuildRoster()
        guildFrame:Show()
        UpdateGuildText()
        if not guildTicker then
            guildTicker = C_Timer.NewTicker(30, function()
                RequestGuildRoster()
                UpdateGuildText()
            end)
        end
    else
        if guildFrame then
            guildFrame:Hide()
            guildFrame:UnregisterEvent("GUILD_ROSTER_UPDATE")
        end
        if guildTicker then
            guildTicker:Cancel()
            guildTicker = nil
        end
    end
end

-- ===== 새 기능 모음 (SGSX): 금고/쐐기 기록/일일 리셋/특성 로드아웃/계정 현황판/아이템 검색 =====
-- 저장 위치: SpecGearSwapDB.sgsx (계정 공용). 캐릭터별 스펙 등록(SpecGearSwapDB["이름-서버"])과 섞이지 않게 따로 둠.
-- 한밤(12.0) API 이름이 패치마다 바뀔 수 있어서, 게임 API 호출은 전부 pcall로 감싸 실패해도 다른 기능이 멈추지 않게 함.
do
    -- 계정 공용 저장소(HanbamAccountDB): 캐릭터별 저장(SpecGearSwapDB)과 따로 두어야 다른 캐릭터 정보가 서로 보임
    local function DBX()
        HanbamAccountDB = HanbamAccountDB or {}
        local d = HanbamAccountDB
        d.chars = d.chars or {}
        d.inv = d.inv or {}
        d.names = d.names or {}
        d.warband = d.warband or { items = {} }
        d.loadouts = d.loadouts or {}
        -- 예전에 캐릭터별 저장소(SpecGearSwapDB.sgsx)에 쌓인 데이터가 있으면 공용 저장소로 한 번 옮김
        local old = SpecGearSwapDB and SpecGearSwapDB.sgsx
        if type(old) == "table" then
            for k, v in pairs(old.chars or {}) do if d.chars[k] == nil then d.chars[k] = v end end
            for k, v in pairs(old.inv or {}) do if d.inv[k] == nil then d.inv[k] = v end end
            for k, v in pairs(old.names or {}) do if d.names[k] == nil then d.names[k] = v end end
            for k, v in pairs(old.loadouts or {}) do if d.loadouts[k] == nil then d.loadouts[k] = v end end
            if old.warband and (old.warband.t or 0) > (d.warband.t or 0) then d.warband = old.warband end
            for _, k in ipairs({ "tpPos", "lustPos" }) do if d[k] == nil then d[k] = old[k] end end
            SpecGearSwapDB.sgsx = nil
        end
        return d
    end
    SGSX.DB = DBX

    local function CharKey() return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?") end
    local function Say(msg) print("|cffffff00[한밤나는한방]|r " .. msg) end
    local function Comma(n)
        local s = tostring(math.floor((tonumber(n) or 0) + 0.5))
        local rev = s:reverse():gsub("(%d%d%d)", "%1,")
        s = rev:reverse()
        if s:sub(1, 1) == "," then s = s:sub(2) end
        return s
    end

    -- ---------- 일일 새로고침 ----------
    -- 주간 새로고침과 같은 시각(KST)에 매일 리셋된다고 보고 계산 (WEEKLY_RESET_HOUR 하나만 바꾸면 같이 바뀜)
    function SGSX.SecondsUntilDailyReset()
        local now = (GetServerTime and GetServerTime()) or time()
        local anchor = (WEEKLY_RESET_HOUR - 9) * 3600
        local day = 86400
        return day - ((now - anchor) % day)
    end

    -- ---------- 위대한 금고 진행도 ----------
    local vaultLabels
    local function VaultTypeLabels()
        if vaultLabels then return vaultLabels end
        vaultLabels = { order = {}, names = {} }
        local T = Enum and Enum.WeeklyRewardChestThresholdType
        local function add(id, name)
            if id and not vaultLabels.names[id] then
                vaultLabels.names[id] = name
                vaultLabels.order[#vaultLabels.order + 1] = id
            end
        end
        add(T and T.Activities or 1, "쐐기")
        add(T and T.Raid or 3, "레이드")
        add(T and T.World or 6, "월드")
        add(T and T.RankedPvP or 2, "PvP")
        return vaultLabels
    end

    -- 돌려주는 값: { {label, done, total, nextText}, ... } (슬롯 달성 수 / 전체 슬롯, 다음 슬롯까지 진행도)
    function SGSX.VaultInfo()
        if not (C_WeeklyRewards and C_WeeklyRewards.GetActivities) then return nil end
        local ok, acts = pcall(C_WeeklyRewards.GetActivities)
        if not ok or type(acts) ~= "table" then return nil end
        local byType = {}
        for _, a in ipairs(acts) do
            byType[a.type] = byType[a.type] or {}
            table.insert(byType[a.type], a)
        end
        local out, L = {}, VaultTypeLabels()
        for _, t in ipairs(L.order) do
            local list = byType[t]
            if list and #list > 0 then
                table.sort(list, function(x, y) return (x.index or 0) < (y.index or 0) end)
                local done, nextText = 0, nil
                for _, a in ipairs(list) do
                    local th, pr = a.threshold or 0, a.progress or 0
                    if th > 0 and pr >= th then
                        done = done + 1
                    elseif not nextText then
                        nextText = pr .. "/" .. th
                    end
                end
                out[#out + 1] = { label = L.names[t], done = done, total = #list, nextText = nextText }
            end
        end
        return out
    end

    function SGSX.HasUnclaimedVault()
        if not (C_WeeklyRewards and C_WeeklyRewards.HasAvailableRewards) then return false end
        local ok, has = pcall(C_WeeklyRewards.HasAvailableRewards)
        return ok and has == true
    end

    -- ---------- 이번 주 쐐기 기록 ----------
    function SGSX.MplusThisWeek()
        if not (C_MythicPlus and C_MythicPlus.GetRunHistory) then return nil end
        local ok, runs = pcall(C_MythicPlus.GetRunHistory, false, true)
        if not ok or type(runs) ~= "table" then return nil end
        local cnt, best = 0, 0
        for _, r in ipairs(runs) do
            if r.completed ~= false and (r.level or 0) > 0 then
                cnt = cnt + 1
                if r.level > best then best = r.level end
            end
        end
        return cnt, best
    end

    -- 서버에서 쐐기 정보를 새로 받아오도록 요청 (20초에 한 번만)
    local lastReq = 0
    function SGSX.RequestData()
        if GetTime() - lastReq < 20 then return end
        lastReq = GetTime()
        if C_MythicPlus and C_MythicPlus.RequestMapInfo then pcall(C_MythicPlus.RequestMapInfo) end
    end

    -- 툴팁이 1초마다 다시 그려지므로 금고/쐐기 조회 결과는 5초 동안 재사용 (호버 시작·금고 갱신 이벤트 때는 비움)
    local cache = {}
    local function Cached(name, fn)
        local c = cache[name]
        local now = GetTime()
        if c and now - c.t < 5 then return c.a, c.b end
        local a, b = fn()
        cache[name] = { t = now, a = a, b = b }
        return a, b
    end
    function SGSX.ClearCache() cache = {} end
    function SGSX.VaultInfoC() return (Cached("vault", SGSX.VaultInfo)) end
    function SGSX.MplusThisWeekC() return Cached("mplus", SGSX.MplusThisWeek) end
    function SGSX.HasUnclaimedVaultC() return (Cached("unclaimed", SGSX.HasUnclaimedVault)) end

    -- ---------- 금고 수령 알림 ----------
    function SGSX.CheckVaultClaim()
        if SpecGearSwapDB.vaultAlertEnabled == false then return end
        if not SGSX.HasUnclaimedVault() then return end
        local msg = "위대한 금고 보상을 아직 받지 않았습니다!"
        Say(msg)
        local shown = false
        if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
            shown = pcall(RaidNotice_AddMessage, RaidWarningFrame, msg, ChatTypeInfo["RAID_WARNING"])
        end
        if not shown and UIErrorsFrame then UIErrorsFrame:AddMessage(msg, 1, 0.82, 0) end
    end

    -- ---------- 공용: 작은 확인창 (StaticPopup 대신 직접 그림 — 블리자드 팝업 오염 방지) ----------
    local promptFrame
    local fontPath = select(1, GameFontNormal:GetFont())
    SGSX.fontPath, SGSX.Say = fontPath, Say
    function SGSX.ShowPrompt(text, onAccept)
        if not promptFrame then
            local f = CreateFrame("Frame", "HanbamPrompt", UIParent)
            f:SetSize(420, 96)
            f:SetPoint("TOP", UIParent, "TOP", 0, -260)
            f:SetFrameStrata("DIALOG")
            f:Hide()
            local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.075, 0.08, 0.09, 0.97); bg:SetAllPoints()
            local ed = f:CreateTexture(nil, "BORDER"); ed:SetColorTexture(0.95, 0.68, 0.20, 0.6)
            ed:SetPoint("TOPLEFT"); ed:SetPoint("TOPRIGHT"); ed:SetHeight(2)
            f.text = f:CreateFontString(nil, "OVERLAY")
            f.text:SetFont(fontPath, 14, "")
            f.text:SetPoint("TOP", 0, -14); f.text:SetWidth(390); f.text:SetJustifyH("CENTER")
            local function Btn(label, x)
                local b = CreateFrame("Button", nil, f)
                b:SetSize(100, 26); b:SetPoint("BOTTOM", x, 12)
                local t = b:CreateTexture(nil, "BACKGROUND"); t:SetColorTexture(0.16, 0.17, 0.19, 1); t:SetAllPoints()
                local h = b:CreateTexture(nil, "HIGHLIGHT"); h:SetColorTexture(0.95, 0.68, 0.20, 0.18); h:SetAllPoints()
                local s = b:CreateFontString(nil, "OVERLAY"); s:SetFont(fontPath, 13, ""); s:SetPoint("CENTER"); s:SetText(label)
                return b
            end
            f.yes = Btn("적용", -56)
            f.no = Btn("무시", 56)
            f.no:SetScript("OnClick", function() f:Hide() end)
            f.yes:SetScript("OnClick", function() f:Hide(); if f.onAccept then f.onAccept() end end)
            promptFrame = f
        end
        promptFrame.text:SetText(text)
        promptFrame.onAccept = onAccept
        promptFrame:Show()
        local token = (promptFrame.token or 0) + 1
        promptFrame.token = token
        C_Timer.After(30, function() if promptFrame.token == token then promptFrame:Hide() end end)
    end

    -- ---------- 상황별 특성 로드아웃 ----------
    SGSX.CTX_NAMES = { mplus = "쐐기", raid = "레이드", pvp = "PvP" }
    SGSX.CTX_ORDER = { "mplus", "raid", "pvp" }

    local function CurrentSpecID()
        local idx = GetSpecialization()
        if not idx then return nil end
        return (GetSpecializationInfo(idx))
    end

    -- 돌려주는 값: specID, 현재 로드아웃 configID, 이름
    function SGSX.CurrentLoadout()
        local specID = CurrentSpecID()
        if not specID then return nil end
        if not (C_ClassTalents and C_ClassTalents.GetLastSelectedSavedConfigID) then return specID end
        local ok, cid = pcall(C_ClassTalents.GetLastSelectedSavedConfigID, specID)
        if not ok or not cid then return specID end
        local okI, info = pcall(C_Traits.GetConfigInfo, cid)
        return specID, cid, (okI and info and info.name) or nil
    end

    function SGSX.GetAssigned(specID, ctx)
        local d = DBX().loadouts[CharKey()]
        return d and d[specID] and d[specID][ctx] or nil
    end

    function SGSX.AssignLoadout(ctx)
        local specID, cid, name = SGSX.CurrentLoadout()
        if not (specID and cid) then Say("현재 특성 세트를 찾을 수 없습니다. 특성 창에서 저장된 세트를 하나 선택한 뒤 다시 눌러주세요."); return end
        local d = DBX().loadouts
        d[CharKey()] = d[CharKey()] or {}
        d[CharKey()][specID] = d[CharKey()][specID] or {}
        d[CharKey()][specID][ctx] = { id = cid, name = name }
        Say(("%s용 특성 세트 지정: %s"):format(SGSX.CTX_NAMES[ctx], name or "?"))
    end

    function SGSX.ClearLoadout(ctx)
        local specID = CurrentSpecID()
        local d = DBX().loadouts[CharKey()]
        if specID and d and d[specID] then d[specID][ctx] = nil end
        Say(("%s용 특성 세트 지정을 해제했습니다."):format(SGSX.CTX_NAMES[ctx]))
    end

    local function ApplyLoadout(specID, entry, ctxName)
        if InCombatLockdown() then Say("전투 중에는 특성을 바꿀 수 없습니다."); return end
        if C_ClassTalents.CanChangeTalents then
            local ok, can, reason = pcall(C_ClassTalents.CanChangeTalents)
            if ok and can == false then
                Say("지금은 특성을 바꿀 수 없습니다" .. (reason and (" (" .. tostring(reason) .. ")") or ""))
                return
            end
        end
        if C_ClassTalents.GetConfigIDsBySpecID then
            local okL, ids = pcall(C_ClassTalents.GetConfigIDsBySpecID, specID)
            if okL and type(ids) == "table" then
                local found = false
                for _, i in ipairs(ids) do if i == entry.id then found = true break end end
                if not found then Say(("지정한 특성 세트 '%s'를 찾을 수 없습니다. 삭제됐다면 다시 지정해주세요."):format(entry.name or "?")); return end
            end
        end
        local ok = pcall(C_ClassTalents.LoadConfig, entry.id, true)
        if ok then Say(("%s용 특성 세트 적용: %s"):format(ctxName, entry.name or "?"))
        else Say("특성 세트 적용에 실패했습니다.") end
    end

    function SGSX.DetectContext()
        local inInst, typ = IsInInstance()
        if not inInst then return nil end
        if typ == "raid" then return "raid" end
        if typ == "pvp" or typ == "arena" then return "pvp" end
        if typ == "party" then
            local _, _, diffID = GetInstanceInfo()
            if diffID == 8 then return "mplus" end -- 8 = 쐐기 던전 난이도
        end
        return nil
    end

    function SGSX.OnEnterWorld(isReload)
        local ctx = SGSX.DetectContext()
        if not ctx then SGSX.lastCtxKey = nil; return end
        local _, _, diffID, _, _, _, _, instID = GetInstanceInfo()
        local key = tostring(instID) .. ":" .. tostring(diffID)
        local same = (SGSX.lastCtxKey == key)
        SGSX.lastCtxKey = key
        if same or isReload then return end -- 같은 던전 안에서 다시 묻지 않고, UI 새로고침 때도 묻지 않음
        if SpecGearSwapDB.ctxLoadoutEnabled ~= true then return end
        local specID, curID = SGSX.CurrentLoadout()
        local entry = specID and SGSX.GetAssigned(specID, ctx)
        if not entry or entry.id == curID then return end
        local ctxName = SGSX.CTX_NAMES[ctx]
        if SpecGearSwapDB.ctxLoadoutAuto == true then
            ApplyLoadout(specID, entry, ctxName)
        else
            SGSX.ShowPrompt(("[%s] 입장 — 특성 세트를 '%s'(으)로 바꿀까요?"):format(ctxName, entry.name or "?"),
                function() ApplyLoadout(specID, entry, ctxName) end)
        end
    end

    -- ---------- 공용: 목록 창 ----------
    local ROW_H = 22
    local function MakeWindow(name, title, w, h, topPad)
        local f = CreateFrame("Frame", name, UIParent)
        f:SetSize(w, h)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true); f:SetClampedToScreen(true); f:EnableMouse(true)
        f:Hide()
        local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.075, 0.08, 0.09, 0.97); bg:SetAllPoints()
        local function Edge(p1, p2, wd, ht)
            local t = f:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.95, 0.68, 0.20, 0.55)
            t:SetPoint(p1); t:SetPoint(p2)
            if wd then t:SetWidth(wd) end
            if ht then t:SetHeight(ht) end
        end
        Edge("TOPLEFT", "TOPRIGHT", nil, 1); Edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
        Edge("TOPLEFT", "BOTTOMLEFT", 1, nil); Edge("TOPRIGHT", "BOTTOMRIGHT", 1, nil)
        if UISpecialFrames then table.insert(UISpecialFrames, name) end

        local bar = CreateFrame("Frame", nil, f)
        bar:SetPoint("TOPLEFT", 1, -1); bar:SetPoint("TOPRIGHT", -1, -1); bar:SetHeight(34)
        bar:EnableMouse(true); bar:RegisterForDrag("LeftButton")
        bar:SetScript("OnDragStart", function() f:StartMoving() end)
        bar:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
        local bb = bar:CreateTexture(nil, "BACKGROUND"); bb:SetColorTexture(0.11, 0.115, 0.13, 1); bb:SetAllPoints()
        f.title = bar:CreateFontString(nil, "OVERLAY")
        f.title:SetFont(fontPath, 15, "OUTLINE"); f.title:SetTextColor(0.95, 0.68, 0.20)
        f.title:SetPoint("LEFT", 14, 0); f.title:SetText(title)
        f.hint = bar:CreateFontString(nil, "OVERLAY")
        f.hint:SetFont(fontPath, 11, ""); f.hint:SetTextColor(0.6, 0.62, 0.66)
        f.hint:SetPoint("RIGHT", -44, 0)
        local close = CreateFrame("Button", nil, bar)
        close:SetSize(34, 34); close:SetPoint("RIGHT", 0, 0)
        local ch = close:CreateTexture(nil, "BACKGROUND"); ch:SetColorTexture(0.8, 0.2, 0.2, 0); ch:SetAllPoints()
        local cx = close:CreateFontString(nil, "OVERLAY"); cx:SetFont(fontPath, 16, "OUTLINE"); cx:SetPoint("CENTER"); cx:SetText("X")
        close:SetScript("OnEnter", function() ch:SetColorTexture(0.8, 0.2, 0.2, 0.9) end)
        close:SetScript("OnLeave", function() ch:SetColorTexture(0.8, 0.2, 0.2, 0) end)
        close:SetScript("OnClick", function() f:Hide() end)

        local sf = CreateFrame("ScrollFrame", nil, f)
        sf:SetPoint("TOPLEFT", 14, -(46 + (topPad or 0)))
        sf:SetPoint("BOTTOMRIGHT", -14, 12)
        local child = CreateFrame("Frame", nil, sf)
        child:SetSize(w - 28, 10)
        sf:SetScrollChild(child)
        sf:EnableMouseWheel(true)
        sf:SetScript("OnMouseWheel", function(self, delta)
            local maxS = math.max(0, child:GetHeight() - self:GetHeight())
            self:SetVerticalScroll(math.min(maxS, math.max(0, self:GetVerticalScroll() - delta * 44)))
        end)
        f.sf, f.child, f.rows = sf, child, {}

        -- rows: { {cells={글자...}, itemID=, onClick=, h=}, ... }  cols: { {x=, w=, right=}, ... }
        function f:SetRows(rows, cols, keepScroll)
            local y = 0
            for i, r in ipairs(rows) do
                local row = self.rows[i]
                if not row then
                    row = CreateFrame("Button", nil, child)
                    row:RegisterForClicks("AnyUp")
                    row.cells = {}
                    row.hl = row:CreateTexture(nil, "HIGHLIGHT"); row.hl:SetColorTexture(1, 1, 1, 0.05); row.hl:SetAllPoints()
                    row:SetScript("OnEnter", function(s)
                        if s.itemID then
                            GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
                            pcall(GameTooltip.SetItemByID, GameTooltip, s.itemID)
                            GameTooltip:Show()
                        end
                    end)
                    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
                    row:SetScript("OnClick", function(s, btn) if s.onClick then s.onClick(s, btn) end end)
                    self.rows[i] = row
                end
                local rh = r.h or ROW_H
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
                row:SetSize(w - 28, rh)
                row.itemID, row.onClick = r.itemID, r.onClick
                for ci, text in ipairs(r.cells) do
                    local fs = row.cells[ci]
                    if not fs then
                        fs = row:CreateFontString(nil, "OVERLAY")
                        fs:SetFont(fontPath, 13, "")
                        fs:SetWordWrap(false)
                        row.cells[ci] = fs
                    end
                    local col = cols[ci] or cols[#cols]
                    fs:ClearAllPoints()
                    fs:SetPoint("TOPLEFT", row, "TOPLEFT", col.x, -3)
                    fs:SetSize(col.w, rh - 3)
                    fs:SetJustifyH(col.right and "RIGHT" or "LEFT")
                    fs:SetText(text)
                    fs:Show()
                end
                for ci = #r.cells + 1, #row.cells do row.cells[ci]:Hide() end
                row:Show()
                y = y + rh
            end
            for i = #rows + 1, #self.rows do self.rows[i]:Hide() end
            child:SetHeight(math.max(10, y))
            if not keepScroll then sf:SetVerticalScroll(0) end
        end
        return f
    end

    local AMBER = "|cfff2ad33"
    local function Head(...) -- 머리글 칸들을 호박색으로
        local t = {}
        for i, s in ipairs({ ... }) do t[i] = AMBER .. s .. "|r" end
        return { cells = t, h = 26 }
    end

    -- ---------- 계정 현황판 ----------
    function SGSX.Snapshot()
        local d = DBX()
        local key = CharKey()
        local c = d.chars[key] or {}
        c.name, c.realm = UnitName("player"), GetRealmName()
        local _, cls = UnitClass("player")
        c.class = cls
        c.level = UnitLevel("player")
        c.gold = GetMoney()
        if GetAverageItemLevel then
            local _, eq = GetAverageItemLevel()
            if eq and eq > 0 then c.ilvl = eq end
        end
        local score
        if C_PlayerInfo and C_PlayerInfo.GetPlayerMythicPlusRatingSummary then
            local ok, s = pcall(C_PlayerInfo.GetPlayerMythicPlusRatingSummary, "player")
            if ok and type(s) == "table" then score = s.currentSeasonScore end
        end
        if not score and C_ChallengeMode and C_ChallengeMode.GetOverallDungeonScore then
            local ok, s = pcall(C_ChallengeMode.GetOverallDungeonScore)
            if ok then score = s end
        end
        if score and score > 0 then c.score = score elseif c.score == nil then c.score = 0 end
        c.t = time()
        d.chars[key] = c
    end

    local snapQueued = false
    function SGSX.QueueSnapshot(delay)
        if snapQueued then return end
        snapQueued = true
        C_Timer.After(delay or 5, function() snapQueued = false; pcall(SGSX.Snapshot) end)
    end

    local function AgoText(t)
        if not t then return "-" end
        local s = math.max(0, time() - t)
        if s < 3600 then return math.max(1, math.floor(s / 60)) .. "분 전" end
        if s < 86400 then return math.floor(s / 3600) .. "시간 전" end
        return math.floor(s / 86400) .. "일 전"
    end

    local charsWin
    function SGSX.ShowChars()
        pcall(SGSX.Snapshot)
        if not charsWin then
            charsWin = MakeWindow("HanbamCharsWindow", "계정 현황판", 660, 420)
            charsWin.hint:SetText("Shift+우클릭: 목록에서 제거")
        end
        local d = DBX()
        local list = {}
        for key, c in pairs(d.chars) do list[#list + 1] = { key = key, c = c } end
        table.sort(list, function(a, b)
            local x, y = a.c.ilvl or 0, b.c.ilvl or 0
            if x ~= y then return x > y end
            return a.key < b.key
        end)
        local rows = { Head("캐릭터", "아이템 레벨", "쐐기 점수", "골드", "마지막 접속") }
        local totalGold = 0
        local here = GetRealmName()
        for _, e in ipairs(list) do
            local c = e.c
            totalGold = totalGold + (c.gold or 0)
            local nameText = c.name or e.key
            local rc = c.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.class]
            if rc then nameText = ("|cff%02x%02x%02x%s|r"):format(math.floor(rc.r * 255 + 0.5), math.floor(rc.g * 255 + 0.5), math.floor(rc.b * 255 + 0.5), nameText) end
            if c.realm and c.realm ~= here then nameText = nameText .. " |cff888888(" .. c.realm .. ")|r" end
            local scoreText = (c.score and c.score > 0) and tostring(math.floor(c.score + 0.5)) or "-"
            if c.score and c.score > 0 and C_ChallengeMode and C_ChallengeMode.GetDungeonScoreRarityColor then
                local ok, col = pcall(C_ChallengeMode.GetDungeonScoreRarityColor, c.score)
                if ok and col and col.WrapTextInColorCode then scoreText = col:WrapTextInColorCode(scoreText) end
            end
            local key = e.key
            rows[#rows + 1] = {
                cells = { nameText, c.ilvl and string.format("%.1f", c.ilvl) or "-", scoreText,
                    Comma(math.floor((c.gold or 0) / 10000)) .. " |cffffd100G|r", AgoText(c.t) },
                onClick = function(_, btn)
                    if btn == "RightButton" and IsShiftKeyDown() then
                        DBX().chars[key] = nil
                        Say(key .. " 을(를) 현황판에서 제거했습니다.")
                        SGSX.ShowChars()
                    end
                end,
            }
        end
        rows[#rows + 1] = { cells = { "", "", "|cff999999합계|r", Comma(math.floor(totalGold / 10000)) .. " |cffffd100G|r", "" }, h = 30 }
        charsWin:SetRows(rows, {
            { x = 4, w = 220 }, { x = 230, w = 90, right = true }, { x = 330, w = 80, right = true },
            { x = 420, w = 130, right = true }, { x = 560, w = 80 },
        })
        charsWin:Show()
    end

    -- ---------- 쐐기 기록 뷰어 ----------
    function SGSX.CollectKeys()
        if not (C_ChallengeMode and C_ChallengeMode.GetMapTable and C_MythicPlus) then return nil end
        local ok, maps = pcall(C_ChallengeMode.GetMapTable)
        if not ok or type(maps) ~= "table" or #maps == 0 then return nil end
        local out = {}
        for _, mapID in ipairs(maps) do
            local okN, name = pcall(C_ChallengeMode.GetMapUIInfo, mapID)
            local e = { name = (okN and name) or ("#" .. tostring(mapID)), level = 0, score = 0, inTime = nil }
            local done = false
            if C_MythicPlus.GetSeasonBestAffixScoreInfoForMap then
                local okA, info, overall = pcall(C_MythicPlus.GetSeasonBestAffixScoreInfoForMap, mapID)
                if okA and type(info) == "table" then
                    local bestScore = -1
                    for _, a in ipairs(info) do
                        if (a.score or 0) > bestScore then
                            bestScore = a.score or 0
                            e.level, e.inTime = a.level or 0, not a.overTime
                        end
                    end
                    e.score = tonumber(overall) or math.max(bestScore, 0)
                    done = true
                end
            end
            if not done and C_MythicPlus.GetSeasonBestForMap then
                local okB, intime, overtime = pcall(C_MythicPlus.GetSeasonBestForMap, mapID)
                if okB then
                    local pick = intime or overtime
                    if type(pick) == "table" then
                        e.level, e.score, e.inTime = pick.level or 0, pick.dungeonScore or 0, (intime ~= nil)
                    end
                end
            end
            out[#out + 1] = e
        end
        table.sort(out, function(a, b)
            if a.score ~= b.score then return a.score < b.score end
            return a.name < b.name
        end)
        return out
    end

    local keysWin
    function SGSX.ShowKeys()
        SGSX.RequestData()
        if not keysWin then
            keysWin = MakeWindow("HanbamKeysWindow", "쐐기 기록", 620, 420)
            keysWin.hint:SetText("점수가 낮은 던전부터 표시")
        end
        local function Build()
            local list = SGSX.CollectKeys()
            local rows = { Head("던전", "최고 단수", "점수", "기록", "") }
            if not list then
                rows[#rows + 1] = { cells = { "|cff999999쐐기 정보를 아직 받지 못했습니다. 잠시 후 다시 열어주세요.|r" } }
                keysWin:SetRows(rows, { { x = 4, w = 560 } })
                return
            end
            local overall
            if C_PlayerInfo and C_PlayerInfo.GetPlayerMythicPlusRatingSummary then
                local ok, s = pcall(C_PlayerInfo.GetPlayerMythicPlusRatingSummary, "player")
                if ok and type(s) == "table" then overall = s.currentSeasonScore end
            end
            for i, e in ipairs(list) do
                local lv = (e.level > 0) and ("+" .. e.level) or "-"
                local sc = (e.score > 0) and tostring(math.floor(e.score + 0.5)) or "-"
                local rec = (e.level > 0) and (e.inTime and "|cff55ff55기한 내|r" or "|cffff5555시간 초과|r") or "|cff999999기록 없음|r"
                rows[#rows + 1] = {
                    cells = { e.name, lv, sc, rec, (i <= 3) and (AMBER .. "▲ 추천|r") or "" },
                }
            end
            rows[#rows + 1] = { cells = { "|cff999999현재 시즌 점수|r", "", overall and tostring(math.floor(overall + 0.5)) or "-", "", "" }, h = 30 }
            rows[#rows + 1] = { cells = { "|cff777777※ 추천 = 점수가 가장 낮은 3개 던전(올릴 여지가 큼)|r" }, h = 26 }
            keysWin:SetRows(rows, {
                { x = 4, w = 220 }, { x = 230, w = 80, right = true }, { x = 320, w = 70, right = true },
                { x = 410, w = 100 }, { x = 520, w = 80 },
            }, true)
        end
        Build()
        keysWin:Show()
        C_Timer.After(1.5, function() if keysWin:IsShown() then Build() end end) -- 서버 응답이 늦게 오는 경우 한 번 더
    end

    -- ---------- 전 캐릭터 아이템 검색 ----------
    local function BagIDs()
        local B = Enum and Enum.BagIndex
        local ids = {}
        if B then
            for _, k in ipairs({ "Backpack", "Bag_1", "Bag_2", "Bag_3", "Bag_4", "ReagentBag" }) do
                if B[k] then ids[#ids + 1] = B[k] end
            end
        end
        if #ids == 0 then ids = { 0, 1, 2, 3, 4, 5 } end
        return ids
    end

    local function BankIDs()
        local B = Enum and Enum.BagIndex
        local bank, wb = {}, {}
        if B then
            for k, v in pairs(B) do
                if type(k) == "string" and type(v) == "number" then
                    if k == "Bank" or k == "Reagentbank" or k:find("^BankBag_") or k:find("^CharacterBankTab_") then
                        bank[#bank + 1] = v
                    elseif k:find("^AccountBankTab_") then
                        wb[#wb + 1] = v
                    end
                end
            end
        end
        if #bank == 0 then bank = { -1, 6, 7, 8, 9, 10, 11 } end
        if #wb == 0 then wb = { 12, 13, 14, 15, 16 } end
        table.sort(bank); table.sort(wb)
        return bank, wb
    end

    local function ScanList(ids)
        local names = DBX().names
        local items, slots = {}, 0
        for _, bag in ipairs(ids) do
            local n = C_Container.GetContainerNumSlots(bag) or 0
            slots = slots + n
            for slot = 1, n do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and info.itemID then
                    items[info.itemID] = (items[info.itemID] or 0) + (info.stackCount or 1)
                    if not names[info.itemID] then
                        local nm = info.hyperlink and info.hyperlink:match("%[(.-)%]")
                        if not nm and C_Item and C_Item.GetItemNameByID then nm = C_Item.GetItemNameByID(info.itemID) end
                        if nm then names[info.itemID] = nm end
                    end
                end
            end
        end
        return items, slots
    end

    function SGSX.ScanBags()
        if InCombatLockdown() or not (C_Container and C_Container.GetContainerNumSlots) then return end
        local d = DBX()
        local key = CharKey()
        d.inv[key] = d.inv[key] or {}
        local items = ScanList(BagIDs())
        d.inv[key].bags = items
        d.inv[key].tBags = time()
    end

    function SGSX.ScanBank()
        if not (C_Container and C_Container.GetContainerNumSlots) then return end
        local d = DBX()
        local key = CharKey()
        local bankIDs, wbIDs = BankIDs()
        local bankItems, bankSlots = ScanList(bankIDs)
        local wbItems, wbSlots = ScanList(wbIDs)
        d.inv[key] = d.inv[key] or {}
        if bankSlots > 0 then d.inv[key].bank = bankItems; d.inv[key].tBank = time() end
        if wbSlots > 0 then d.warband = { items = wbItems, t = time() } end
    end

    local bagScanQueued, bankScanQueued = false, false
    local function QueueBags()
        if bagScanQueued then return end
        bagScanQueued = true
        C_Timer.After(4, function() bagScanQueued = false; pcall(SGSX.ScanBags) end)
    end
    local function QueueBank()
        if bankScanQueued then return end
        bankScanQueued = true
        C_Timer.After(1, function() bankScanQueued = false; if SGSX.bankOpen then pcall(SGSX.ScanBank) end end)
    end

    local findWin, findBox
    local function ItemIconTag(itemID)
        local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        if fn then
            local ok, _, _, _, _, icon = pcall(fn, itemID)
            if ok and icon then return "|T" .. icon .. ":14:14:0:-1|t " end
        end
        return ""
    end

    function SGSX.RunSearch(q)
        if not findWin then return end
        q = (q or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        local rows = {}
        if q == "" then
            rows[1] = { cells = { "|cff999999검색어를 입력하세요. (가방은 자동, 은행·전투부대 은행은 각각 한 번 열어야 기록됩니다)|r" } }
            findWin:SetRows(rows, { { x = 4, w = 580 } })
            return
        end
        local d = DBX()
        local hits = {}
        local function add(itemID, who, kind, count)
            local name = d.names[itemID]
            if not name or not name:lower():find(q, 1, true) then return end
            local h = hits[itemID]
            if not h then h = { name = name, total = 0, who = {} }; hits[itemID] = h end
            h.total = h.total + count
            h.who[who] = h.who[who] or {}
            h.who[who][kind] = (h.who[who][kind] or 0) + count
        end
        for key, inv in pairs(d.inv) do
            for itemID, n in pairs(inv.bags or {}) do add(itemID, key, "가방", n) end
            for itemID, n in pairs(inv.bank or {}) do add(itemID, key, "은행", n) end
        end
        for itemID, n in pairs((d.warband and d.warband.items) or {}) do add(itemID, "__WB", "전투부대 은행", n) end

        local sorted = {}
        for itemID, h in pairs(hits) do sorted[#sorted + 1] = { id = itemID, h = h } end
        table.sort(sorted, function(a, b) return a.h.name < b.h.name end)
        local LIMIT, shown = 40, 0
        for _, s in ipairs(sorted) do
            if shown >= LIMIT then break end
            shown = shown + 1
            rows[#rows + 1] = { cells = { ItemIconTag(s.id) .. s.h.name .. "  |cffffd100x" .. Comma(s.h.total) .. "|r" }, itemID = s.id, h = 24 }
            local whoKeys = {}
            for who in pairs(s.h.who) do whoKeys[#whoKeys + 1] = who end
            table.sort(whoKeys)
            for _, who in ipairs(whoKeys) do
                local parts = {}
                for _, kind in ipairs({ "가방", "은행", "전투부대 은행" }) do
                    local n = s.h.who[who][kind]
                    if n then parts[#parts + 1] = kind .. " " .. Comma(n) end
                end
                local label = (who == "__WB") and "전투부대" or who
                rows[#rows + 1] = { cells = { "|cffaaaaaa      " .. label .. "|r  " .. table.concat(parts, " · ") }, itemID = s.id }
            end
        end
        if #sorted == 0 then
            rows[1] = { cells = { "|cff999999검색 결과가 없습니다.|r" } }
        elseif #sorted > LIMIT then
            rows[#rows + 1] = { cells = { ("|cff777777… 외 %d개 (검색어를 더 구체적으로 입력하세요)|r"):format(#sorted - LIMIT) } }
        end
        findWin:SetRows(rows, { { x = 4, w = 580 } })
    end

    function SGSX.ShowFind(q)
        if not findWin then
            findWin = MakeWindow("HanbamFindWindow", "아이템 검색", 620, 480, 34)
            findWin.hint:SetText("아이템에 마우스를 올리면 정보 표시")
            local box = CreateFrame("EditBox", "HanbamFindBox", findWin, "InputBoxTemplate")
            box:SetSize(560, 24)
            box:SetPoint("TOPLEFT", findWin, "TOPLEFT", 24, -44)
            box:SetAutoFocus(false)
            box:SetFont(fontPath, 14, "")
            box:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
            box:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
            local pending = 0
            box:SetScript("OnTextChanged", function(s)
                pending = pending + 1
                local my = pending
                C_Timer.After(0.25, function() if my == pending then SGSX.RunSearch(s:GetText()) end end)
            end)
            findBox = box
        end
        findWin:Show()
        if q and q ~= "" then findBox:SetText(q); SGSX.RunSearch(q) else SGSX.RunSearch(findBox:GetText()) end
        findBox:SetFocus()
    end

    -- ---------- 이벤트 ----------
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED",
        "PLAYER_MONEY", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LOGOUT", "PLAYER_REGEN_ENABLED", "CHALLENGE_MODE_COMPLETED",
        "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    local sessionStarted = false
    ev:SetScript("OnEvent", function(self, event, a1, a2)
        if event == "PLAYER_ENTERING_WORLD" then
            SGSX.QueueSnapshot(6)
            QueueBags()
            C_Timer.After(3, function() pcall(SGSX.OnEnterWorld, a2 == true) end)
            if not sessionStarted and (a1 == true or a2 == true) then
                sessionStarted = true
                C_Timer.After(12, function() pcall(SGSX.CheckVaultClaim) end)
            end
        elseif event == "BAG_UPDATE_DELAYED" then
            QueueBags()
            if SGSX.bankOpen then QueueBank() end
        elseif event == "BANKFRAME_OPENED" then
            SGSX.bankOpen = true
            C_Timer.After(0.7, function() if SGSX.bankOpen then pcall(SGSX.ScanBank) end end)
        elseif event == "BANKFRAME_CLOSED" then
            SGSX.bankOpen = false
        elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" or event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
            local T = Enum and Enum.PlayerInteractionType
            if T and (a1 == T.Banker or a1 == T.AccountBanker) then
                if event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
                    SGSX.bankOpen = true
                    C_Timer.After(0.7, function() if SGSX.bankOpen then pcall(SGSX.ScanBank) end end)
                else
                    SGSX.bankOpen = false
                end
            end
        elseif event == "PLAYER_REGEN_ENABLED" then
            QueueBags()
        elseif event == "PLAYER_LOGOUT" then
            pcall(SGSX.Snapshot)
        else -- 골드/장비/쐐기 완료
            SGSX.QueueSnapshot(event == "PLAYER_MONEY" and 8 or 10)
        end
    end)

    -- ---------- 슬래시 명령 ----------
    function SGSX.Slash(cmd, arg)
        if cmd == "find" or cmd == "검색" then SGSX.ShowFind(arg); return true end
        if cmd == "chars" or cmd == "현황판" then SGSX.ShowChars(); return true end
        if cmd == "keys" or cmd == "쐐기" then SGSX.ShowKeys(); return true end
        if cmd == "loadout" or cmd == "로드아웃" then
            local sub, ctx = (arg or ""):match("^(%S*)%s*(%S*)$")
            if (sub == "set" or sub == "clear") and SGSX.CTX_NAMES[ctx] then
                if sub == "set" then SGSX.AssignLoadout(ctx) else SGSX.ClearLoadout(ctx) end
            else
                Say("/hb loadout set|clear mplus|raid|pvp  -- 현재 특성 세트를 그 상황용으로 지정/해제")
            end
            return true
        end
        return false
    end
end


-- ===== 파티 도우미 모음 (SolaQoL 방식 기능): 알림 / 파티원 검사 / 쐐기 순간이동 팝업 / 블러드 =====
-- 한밤(12.0)은 전투 중 일부 정보를 "비밀값"으로 가리므로, 값 읽기는 전부 보호(pcall + issecretvalue)하고
-- 읽을 수 없으면 해당 기능만 조용히 포기하도록 만들었음.
do
    local fontPath, Say = SGSX.fontPath, SGSX.Say
    local function Secret(v) return issecretvalue and issecretvalue(v) or false end
    local function On(key, default)
        local v = SpecGearSwapDB[key]
        if v == nil then return default end
        return v
    end
    local function Center(msg)
        local shown = false
        if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
            shown = pcall(RaidNotice_AddMessage, RaidWarningFrame, msg, ChatTypeInfo["RAID_WARNING"])
        end
        if not shown and UIErrorsFrame then UIErrorsFrame:AddMessage(msg, 1, 0.82, 0) end
    end
    local function Sound(id)
        if id then pcall(PlaySound, id) end
    end
    local K = SOUNDKIT or {}

    -- 공용: 화면에 놓는 작은 패널 (Shift+드래그로 이동, 위치 저장)
    local function SavePos(f, key)
        local p, _, rp, x, y = f:GetPoint()
        SGSX.DB()[key] = { p, rp, x, y }
    end
    local function RestorePos(f, key, dp, drp, dx, dy)
        local pos = SGSX.DB()[key]
        f:ClearAllPoints()
        if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
        else f:SetPoint(dp, UIParent, drp, dx, dy) end
    end

    ------------------------------------------------------------------
    -- 1) 사운드 / 작업표시줄 알림
    ------------------------------------------------------------------
    -- 풀파티 소리 선택지 (설정창에서 클릭으로 바꿈)
    local FULL_SOUNDS = {
        { "레디 체크", K.READY_CHECK or 8960 },
        { "공격대 경보", K.RAID_WARNING or 8959 },
        { "퀘스트 완료", K.IG_QUEST_LIST_COMPLETE or 878 },
        { "레벨 업", K.LEVELUP or 888 },
        { "파티 초대", K.IG_PLAYER_INVITE or 880 },
        { "지도 핑", K.MAP_PING or 3175 },
        { "소리 없음", false },
    }
    SGSX.FULL_SOUNDS = FULL_SOUNDS

    -- 화면 상단 "풀파티" 표시: 잠깐 떴다가 서서히 사라짐
    local banner
    local function ShowFullBanner()
        if not banner then
            local f = CreateFrame("Frame", "HanbamFullPartyBanner", UIParent)
            f:SetSize(210, 44)
            f:SetPoint("TOP", UIParent, "TOP", 0, -90)
            f:SetFrameStrata("HIGH")
            f:Hide()
            local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.05, 0.055, 0.065, 0.9); bg:SetAllPoints()
            local ln = f:CreateTexture(nil, "BORDER"); ln:SetColorTexture(0.95, 0.68, 0.20, 0.9)
            ln:SetPoint("BOTTOMLEFT"); ln:SetPoint("BOTTOMRIGHT"); ln:SetHeight(2)
            f.text = f:CreateFontString(nil, "OVERLAY")
            f.text:SetFont(SGSX.fontPath, 19, "")
            f.text:SetShadowOffset(1, -1); f.text:SetShadowColor(0, 0, 0, 1)
            f.text:SetPoint("CENTER", 0, 1)
            f:SetScript("OnUpdate", function(self)
                local t = GetTime() - (self.t0 or 0)
                if t < 3.5 then self:SetAlpha(1)
                elseif t < 4.5 then self:SetAlpha(4.5 - t)
                else self:Hide() end
            end)
            banner = f
        end
        -- 문구는 설정창에서 바꾼 값 (비워두면 기본값)
        local txt = SpecGearSwapDB.paFullText
        if txt == nil or txt == "" then txt = "풀파티" end
        banner.text:SetText("|cffffd100" .. txt .. "|r")
        banner:SetWidth(math.max(150, banner.text:GetStringWidth() + 64))
        banner.t0 = GetTime()
        banner:SetAlpha(1)
        banner:Show()
    end

    local function PlayFullSound()
        if not On("paSound", true) then return end
        local e = FULL_SOUNDS[On("paFullSound", 1)] or FULL_SOUNDS[1]
        if e and e[2] then Sound(e[2]) end
    end

    -- 설정창/명령어 미리보기용
    function SGSX.TestFull()
        ShowFullBanner()
        PlayFullSound()
    end

    local function Ping(kind)
        if kind == "full" then
            PlayFullSound()
        elseif On("paSound", true) then
            local id
            if kind == "applicant" then id = K.UI_GROUP_FINDER_RECEIVE_APPLICATION or K.IG_QUEST_LIST_OPEN or 875
            else id = K.IG_PLAYER_INVITE or 880 end
            Sound(id)
        end
        if On("paFlash", true) and FlashClientIcon then pcall(FlashClientIcon) end
    end

    local lastCount = 0
    local function OnRoster()
        local n = IsInGroup() and GetNumGroupMembers() or 0
        if lastCount > 0 and n > lastCount then
            if n >= 5 and lastCount < 5 and not IsInRaid() and On("paFull", true) then
                Ping("full"); ShowFullBanner()
            elseif On("paJoin", true) then
                Ping("join")
            end
        end
        lastCount = n
        if n == 0 and SGSX.HideTeleport then SGSX.HideTeleport() end
        if n == 0 then SGSX.summaryKey = nil; SGSX.summaryPartial = false end
    end

    ------------------------------------------------------------------
    -- 2) 파티원 전문화 / 아이템 레벨 검사
    ------------------------------------------------------------------
    local specCache = {}          -- guid -> { spec=, ilvl=, name=, class=, t= }
    local queue, pending, pumping = {}, nil, false
    local requestedAt = {}        -- guid -> 마지막 요청 시각 (같은 사람을 자꾸 검사하지 않게)

    local function SafeGUID(unit)
        if not unit then return nil end
        local ok, g = pcall(UnitGUID, unit)
        if not ok or g == nil or Secret(g) then return nil end
        return g
    end

    local function Process(unit, guid)
        local specID = GetInspectSpecialization and GetInspectSpecialization(unit)
        local specName, specIcon, specRole
        if specID and specID > 0 then
            local fn = GetSpecializationInfoByID or GetSpecializationInfoForSpecID
            if fn then
                local ok, _, nm, _, ic, rl = pcall(fn, specID)
                if ok then specName, specIcon, specRole = nm, ic, rl end
            end
        end
        local ilvl
        if C_PaperDollInfo and C_PaperDollInfo.GetInspectItemLevel then
            local ok, v = pcall(C_PaperDollInfo.GetInspectItemLevel, unit)
            if ok and type(v) == "number" and not Secret(v) and v > 0 then ilvl = v end
        end
        local _, class = UnitClass(unit)
        local d = { spec = specName, icon = specIcon, role = specRole, ilvl = ilvl, name = UnitName(unit), class = class, t = GetTime() }
        specCache[guid] = d
        return d
    end

    local function Pump()
        if pumping then return end
        pumping = true
        local function step()
            if pending and GetTime() - pending.t > 6 then pending = nil end
            if not pending then
                local item = table.remove(queue, 1)
                if item then
                    local unit, guid = item.unit, item.guid
                    if UnitExists(unit) and SafeGUID(unit) == guid and not InCombatLockdown()
                        and not (InspectFrame and InspectFrame:IsShown())
                        and CanInspect and CanInspect(unit) and CheckInteractDistance(unit, 1) then
                        pending = { unit = unit, guid = guid, t = GetTime() }
                        requestedAt[guid] = GetTime()
                        NotifyInspect(unit)
                    elseif (item.tries or 0) < 3 then
                        item.tries = (item.tries or 0) + 1
                        queue[#queue + 1] = item -- 거리/전투 때문에 못 했으면 나중에 다시
                    end
                end
            end
            if #queue > 0 or pending then
                C_Timer.After(1.6, step)
            else
                pumping = false
            end
        end
        C_Timer.After(0.3, step)
    end

    local function Enqueue(unit, guid)
        if specCache[guid] and GetTime() - specCache[guid].t < 600 then return end
        if requestedAt[guid] and GetTime() - requestedAt[guid] < 8 then return end
        for _, it in ipairs(queue) do if it.guid == guid then return end end
        queue[#queue + 1] = { unit = unit, guid = guid }
        Pump()
    end

    -- ===== 파티 구성 요약: 파티원이 모이면 전문화·템렙을 한 번에 정리해 채팅창(나에게만)에 표시 =====
    local function MyEntry()
        local idx = GetSpecialization()
        local _, nm, _, ic, rl
        if idx then _, nm, _, ic, rl = GetSpecializationInfo(idx) end
        local _, eq = GetAverageItemLevel()
        local _, class = UnitClass("player")
        return { name = UnitName("player"), class = class, spec = nm, icon = ic, role = rl, ilvl = (eq and eq > 0) and eq or nil, me = true }
    end

    local function PartyEntries()
        local list, complete = { MyEntry() }, true
        for i = 1, GetNumGroupMembers() - 1 do
            local unit = "party" .. i
            local guid = SafeGUID(unit)
            if guid then
                local d = specCache[guid]
                if d and GetTime() - d.t < 600 then
                    list[#list + 1] = d
                else
                    complete = false
                    local _, class = UnitClass(unit)
                    list[#list + 1] = { name = UnitName(unit), class = class, unknown = true }
                end
            end
        end
        return list, complete
    end

    local function PrintSummary(list)
        local ROLE_ORDER = { TANK = 1, HEALER = 2 }
        table.sort(list, function(a, b)
            local x, y = ROLE_ORDER[a.role or ""] or 3, ROLE_ORDER[b.role or ""] or 3
            if x ~= y then return x < y end
            return (a.ilvl or 0) > (b.ilvl or 0)
        end)
        local _, myIlvl = GetAverageItemLevel()
        local t, h, dps, sum, cnt = 0, 0, 0, 0, 0
        for _, e in ipairs(list) do
            if e.role == "TANK" then t = t + 1 elseif e.role == "HEALER" then h = h + 1 elseif e.role then dps = dps + 1 end
            if e.ilvl then sum = sum + e.ilvl; cnt = cnt + 1 end
        end
        local head = ("|cffffd100파티 구성|r  탱 %d · 힐 %d · 딜 %d"):format(t, h, dps)
        if cnt > 0 then head = head .. ("  |  평균 템렙 %.1f"):format(sum / cnt) end
        print("|cffffff00[한밤나는한방]|r " .. head)
        for _, e in ipairs(list) do
            local c = e.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.class]
            local name = e.name or "?"
            if c then name = ("|cff%02x%02x%02x%s|r"):format(math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5), name) end
            local icon = e.icon and ("|T" .. e.icon .. ":14:14:0:0:64:64:5:59:5:59|t ") or "      "
            local info
            if e.unknown then
                info = "|cff888888확인하지 못함|r"
            else
                info = (e.spec or "전문화 ?")
                if e.ilvl then
                    local txt = string.format("%.1f", e.ilvl)
                    if not e.me and type(myIlvl) == "number" and myIlvl > 0 then
                        local diff = e.ilvl - myIlvl
                        if math.abs(diff) >= 0.5 then
                            txt = txt .. (diff > 0 and " |cff55ff55+" or " |cffff6666") .. string.format("%.1f", diff) .. "|r"
                        end
                    end
                    info = info .. "  ·  " .. txt
                end
            end
            print("   " .. icon .. name .. "  " .. info)
        end
    end

    local summaryToken = 0
    local function TrySummary(token, tries)
        if token ~= summaryToken then return end
        if not IsInGroup() or IsInRaid() then return end
        local list, complete = PartyEntries()
        if complete or tries >= 6 then
            local keyParts = {}
            for i = 1, GetNumGroupMembers() - 1 do keyParts[#keyParts + 1] = SafeGUID("party" .. i) or "?" end
            table.sort(keyParts)
            local key = table.concat(keyParts, ",")
            if SGSX.summaryKey ~= key then
                SGSX.summaryKey = key
                SGSX.summaryPartial = not complete -- 일부를 못 읽었으면, 나중에 다 읽히는 순간 한 번 더 정리해서 보여줌
                PrintSummary(list)
            end
        else
            -- 아직 거리가 멀어서 못 읽은 파티원은 다시 요청해 둠
            for i = 1, GetNumGroupMembers() - 1 do
                local unit = "party" .. i
                local guid = SafeGUID(unit)
                if guid and not (specCache[guid] and GetTime() - specCache[guid].t < 600) then Enqueue(unit, guid) end
            end
            C_Timer.After(3, function() TrySummary(token, tries + 1) end)
        end
    end

    -- 파티원만 조용히 검사하고(공격대·지나가는 사람은 제외), 모이는 걸 잠시 기다렸다가 한 번만 출력
    local seenMembers = {}
    local function OnRosterSummary()
        if not IsInGroup() then
            for k in pairs(specCache) do specCache[k] = nil end
            for k in pairs(requestedAt) do requestedAt[k] = nil end
        end
        if not On("insSummary", true) or not IsInGroup() or IsInRaid() then seenMembers = {}; return end
        local now = {}
        for i = 1, GetNumGroupMembers() - 1 do
            local unit = "party" .. i
            local guid = SafeGUID(unit)
            if guid then
                now[guid] = true
                if not seenMembers[guid] then Enqueue(unit, guid) end
            end
        end
        seenMembers = now
        summaryToken = summaryToken + 1
        local my = summaryToken
        C_Timer.After(4, function() TrySummary(my, 0) end)
    end

    local function OnInspectReady(guid)
        if not (pending and pending.guid == guid) then return end
        local unit = pending.unit
        pending = nil
        if SafeGUID(unit) ~= guid then return end
        Process(unit, guid)
        if not (InspectFrame and InspectFrame:IsShown()) and ClearInspectPlayer then ClearInspectPlayer() end
        if SGSX.summaryPartial and IsInGroup() and not IsInRaid() then
            local list, complete = PartyEntries()
            if complete then SGSX.summaryPartial = false; PrintSummary(list) end
        end
    end

    ------------------------------------------------------------------
    -- 3) 쐐기 파티 가입 시 순간이동 팝업
    ------------------------------------------------------------------
    -- 후보로만 쓰는 주문 ID (일반 주문서 전체도 같이 훑고, 설명에 던전 이름이 들어 있는 주문을 순간이동으로 판단함)
    local TP_HINT = { 1254400, 393273, 159898, 1254555, 1254551 }
    local tpCache = {}
    local function Norm(s)
        if type(s) ~= "string" then return "" end
        return (s:lower():gsub("[%p%s]", ""))
    end
    local function SpellDesc(id)
        if not (C_Spell and C_Spell.GetSpellDescription) then return nil end
        local ok, d = pcall(C_Spell.GetSpellDescription, id)
        if ok and type(d) == "string" and not Secret(d) then return d end
        return nil
    end

    local function SpellBookSpells()
        local ids, seen = {}, {}
        local function add(id) if id and not seen[id] then seen[id] = true; ids[#ids + 1] = id end end
        local SB = C_SpellBook
        if SB and SB.GetNumSpellBookSkillLines and SB.GetSpellBookSkillLineInfo and SB.GetSpellBookItemInfo then
            local bank = (Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
            for line = 1, SB.GetNumSpellBookSkillLines() do
                local okL, li = pcall(SB.GetSpellBookSkillLineInfo, line)
                if okL and li then
                    local first, cnt = li.itemIndexOffset or 0, li.numSpellBookItems or 0
                    for i = first + 1, first + cnt do
                        local okI, it = pcall(SB.GetSpellBookItemInfo, i, bank)
                        if okI and it and it.spellID and not it.isPassive then add(it.spellID) end
                    end
                end
            end
        end
        for _, id in ipairs(TP_HINT) do
            if (IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id)) then add(id) end
        end
        return ids
    end

    -- 던전 이름으로 순간이동 주문을 찾음. 돌려주는 값: 주문 ID(없으면 nil), 아직 설명을 못 불러온 주문이 있는지
    local function FindTeleport(name)
        local key = Norm(name)
        if key == "" then return nil end
        if tpCache[key] then return tpCache[key] end
        local unloaded = false
        for _, id in ipairs(SpellBookSpells()) do
            local d = SpellDesc(id)
            if not d or d == "" then
                if C_Spell and C_Spell.RequestLoadSpellData then pcall(C_Spell.RequestLoadSpellData, id) end
                unloaded = true
            elseif Norm(d):find(key, 1, true) then
                tpCache[key] = id
                return id
            end
        end
        return nil, unloaded
    end

    local tp, tpToken = nil, 0
    -- 던전 전용 아이콘: 쐐기 던전 목록에서 이름이 맞는 것을 찾음 (없으면 주문 아이콘 사용)
    local function MapIconFor(name)
        if not (C_ChallengeMode and C_ChallengeMode.GetMapTable and C_ChallengeMode.GetMapUIInfo) then return nil end
        local key = Norm(name)
        if key == "" then return nil end
        local ok, maps = pcall(C_ChallengeMode.GetMapTable)
        if not ok or type(maps) ~= "table" then return nil end
        for _, mapID in ipairs(maps) do
            local okN, nm, _, _, tex = pcall(C_ChallengeMode.GetMapUIInfo, mapID)
            if okN and type(nm) == "string" and tex then
                local nk = Norm(nm)
                if nk == key or nk:find(key, 1, true) or key:find(nk, 1, true) then return tex end
            end
        end
        return nil
    end

    local function Edge(f, p1, p2, w, h, a)
        local t = f:CreateTexture(nil, "BORDER"); t:SetColorTexture(1, 1, 1, a)
        t:SetPoint(p1); t:SetPoint(p2)
        if w then t:SetWidth(w) end
        if h then t:SetHeight(h) end
    end

    local function BuildTeleport()
        if tp then return tp end
        local f = CreateFrame("Frame", "HanbamTeleportPopup", UIParent)
        f:SetSize(200, 58)
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true); f:SetClampedToScreen(true); f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(s) if IsShiftKeyDown() then s:StartMoving() end end)
        f:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); SavePos(s, "tpPos") end)
        f:Hide()
        local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.05, 0.055, 0.065, 0.92); bg:SetAllPoints()
        Edge(f, "TOPLEFT", "TOPRIGHT", nil, 1, 0.08); Edge(f, "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1, 0.08)
        Edge(f, "TOPLEFT", "BOTTOMLEFT", 1, nil, 0.08); Edge(f, "TOPRIGHT", "BOTTOMRIGHT", 1, nil, 0.08)

        -- 순간이동 버튼 (보안 버튼: 전투 중에는 설정/표시 변경 불가)
        local b = CreateFrame("Button", "HanbamTeleportButton", f, "SecureActionButtonTemplate")
        b:SetSize(42, 42); b:SetPoint("LEFT", 8, 0)
        b:RegisterForClicks("AnyUp", "AnyDown")
        local ring = b:CreateTexture(nil, "BACKGROUND"); ring:SetColorTexture(1, 1, 1, 0.16)
        ring:SetPoint("TOPLEFT", -1, 1); ring:SetPoint("BOTTOMRIGHT", 1, -1)
        b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetAllPoints(); b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate"); b.cd:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 1, 1, 0.18); hl:SetAllPoints()
        b:SetScript("OnEnter", function(s)
            GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
            if s.spellID then
                pcall(GameTooltip.SetSpellByID, GameTooltip, s.spellID)
            else
                GameTooltip:AddLine("순간이동 주문이 없습니다", 1, 0.5, 0.2)
                GameTooltip:AddLine("쐐기 +10 이상을 제한시간 안에 클리어하면 해금됩니다", 0.7, 0.7, 0.7, true)
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.btn = b

        f.title = f:CreateFontString(nil, "OVERLAY")
        f.title:SetFont(fontPath, 16, "")
        f.title:SetShadowOffset(1, -1); f.title:SetShadowColor(0, 0, 0, 1)
        f.title:SetPoint("LEFT", b, "RIGHT", 12, 0); f.title:SetJustifyH("LEFT"); f.title:SetWordWrap(false)

        -- 닫기: 마우스를 올렸을 때만 보임
        local close = CreateFrame("Button", nil, f)
        close:SetSize(16, 16); close:SetPoint("TOPRIGHT", -3, -3)
        local cx = close:CreateFontString(nil, "OVERLAY"); cx:SetFont(fontPath, 12, ""); cx:SetPoint("CENTER"); cx:SetText("x")
        close:SetAlpha(0)
        close:SetScript("OnClick", function() f:Hide() end)
        close:SetScript("OnEnter", function(s) s:SetAlpha(1) end)
        close:SetScript("OnLeave", function(s) s:SetAlpha(0) end)
        f:SetScript("OnEnter", function() close:SetAlpha(0.6) end)
        f:SetScript("OnLeave", function() close:SetAlpha(0) end)
        f:SetScript("OnShow", function() if SGSX.partyEv then pcall(SGSX.partyEv.RegisterEvent, SGSX.partyEv, "SPELL_UPDATE_COOLDOWN") end end)
        f:SetScript("OnHide", function() if SGSX.partyEv then pcall(SGSX.partyEv.UnregisterEvent, SGSX.partyEv, "SPELL_UPDATE_COOLDOWN") end end)
        tp = f
        return f
    end

    local function UpdateTeleportCooldown()
        if not (tp and tp:IsShown() and tp.btn.spellID and C_Spell and C_Spell.GetSpellCooldown) then return end
        local ok, info = pcall(C_Spell.GetSpellCooldown, tp.btn.spellID)
        if ok and info and not Secret(info.startTime) and not Secret(info.duration) and (info.duration or 0) > 1.6 then
            pcall(tp.btn.cd.SetCooldown, tp.btn.cd, info.startTime, info.duration)
        else
            pcall(tp.btn.cd.Clear, tp.btn.cd)
        end
    end

    local pendingTp
    -- inCombat=true 이면 버튼 속성은 건드리지 않고(전투 중 변경 불가) 모양만 먼저 보여줌
    local function ApplyTeleport(name, id, inCombat)
        local f = BuildTeleport()
        f.title:SetText(name)
        f.title:SetWidth(f.title:GetStringWidth() + 4)
        f:SetWidth(math.max(160, 8 + 42 + 12 + f.title:GetStringWidth() + 24))
        local icon = MapIconFor(name)
        if not icon and id and C_Spell and C_Spell.GetSpellInfo then
            local okI, si = pcall(C_Spell.GetSpellInfo, id)
            if okI and si then icon = si.iconID end
        end
        f.btn.icon:SetTexture(icon or 134400)
        f.btn.icon:SetDesaturated(not id)
        f.title:SetTextColor(id and 1 or 0.65, id and 1 or 0.67, id and 1 or 0.7)
        f.btn.spellID = id
        if not inCombat then
            f.btn:SetAttribute("type1", id and "spell" or nil)
            f.btn:SetAttribute("spell1", id)
        end
        f:Show()
        UpdateTeleportCooldown()
    end

    function SGSX.HideTeleport() if tp then tp:Hide() end end

    function SGSX.ShowTeleport(name, tries)
        tries = tries or 0
        if not name or name == "" then return end
        local f = BuildTeleport()
        RestorePos(f, "tpPos", "TOP", "TOP", 0, -170)
        local id, unloaded = FindTeleport(name)
        if not id and unloaded and tries < 3 then
            -- 주문 설명이 아직 로드 중이면 잠시 뒤 다시 찾음
            C_Timer.After(1, function() SGSX.ShowTeleport(name, tries + 1) end)
            return
        end
        if InCombatLockdown() then
            -- 보안 버튼은 전투 중 바꿀 수 없으므로 모양만 먼저 보여주고, 전투가 끝나면 클릭 기능을 켬
            pendingTp = { name = name, id = id }
            ApplyTeleport(name, id, true)
        else
            ApplyTeleport(name, id)
        end
        tpToken = tpToken + 1
        local my = tpToken
        C_Timer.After(900, function() if tp and my == tpToken then tp:Hide() end end)
    end

    -- 파티 신청 상태 추적: 신청/초대 시점에 던전 이름을 기억해 두고, 초대 수락 때 팝업
    local appDungeon = {}
    local function ActivityNameOf(info)
        if not info then return nil, nil end
        local actID = (info.activityIDs and info.activityIDs[1]) or info.activityID
        if not actID or not (C_LFGList and C_LFGList.GetActivityInfoTable) then return nil, nil end
        local ok, ai = pcall(C_LFGList.GetActivityInfoTable, actID)
        if not ok or not ai then return nil, nil end
        local nm = ai.shortName
        if not nm or nm == "" then nm = (ai.fullName or ""):gsub("%s*%(.-%)", "") end
        return nm, ai
    end
    local function OnAppStatus(resultID, newStatus)
        if newStatus == "applied" or newStatus == "invited" then
            local ok, info = pcall(C_LFGList.GetSearchResultInfo, resultID)
            if ok and info then
                local nm, ai = ActivityNameOf(info)
                if nm then appDungeon[resultID] = { name = nm, mplus = ai and ai.isMythicPlusActivity } end
            end
        elseif newStatus == "inviteaccepted" then
            if not On("tpEnabled", true) then return end
            local d = appDungeon[resultID]
            if not d then
                local ok, info = pcall(C_LFGList.GetSearchResultInfo, resultID)
                if ok and info then
                    local nm, ai = ActivityNameOf(info)
                    if nm then d = { name = nm, mplus = ai and ai.isMythicPlusActivity } end
                end
            end
            if d then
                if d.mplus == false and On("tpMplusOnly", true) then return end
                SGSX.ShowTeleport(d.name)
            end
        elseif newStatus == "declined" or newStatus == "cancelled" or newStatus == "timedout" or newStatus == "failed" then
            appDungeon[resultID] = nil
        end
    end

    ------------------------------------------------------------------
    -- 4) 블러드 알림 / 지속시간 바
    ------------------------------------------------------------------
    local SATED = { 57723, 57724, 80354, 95809, 160455, 264689, 390435 }
    local LUST = { 2825, 32182, 80353, 90355, 160452, 264667, 390386, 381301, 1243972 }
    local LUST_SET = {}
    for _, id in ipairs(LUST) do LUST_SET[id] = true end
    local LUST_CLASS = { SHAMAN = true, MAGE = true, HUNTER = true, EVOKER = true }
    local LUST_DURATION, SATED_DURATION = 40, 600

    local bar
    local lustEnd
    local satedPresent, satedStart, satedAlerted = false, nil, false
    local pollCount, enteredAt = 0, 0

    local function BuildBar()
        if bar then return bar end
        local f = CreateFrame("Frame", "HanbamLustBar", UIParent)
        f:SetSize(220, 24)
        f:SetFrameStrata("MEDIUM")
        f:SetMovable(true); f:SetClampedToScreen(true); f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(s) if IsShiftKeyDown() then s:StartMoving() end end)
        f:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); SavePos(s, "lustPos") end)
        f:Hide()
        local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0, 0, 0, 0.6); bg:SetAllPoints()
        f.fill = f:CreateTexture(nil, "ARTWORK"); f.fill:SetColorTexture(0.9, 0.35, 0.1, 0.95)
        f.fill:SetPoint("TOPLEFT"); f.fill:SetPoint("BOTTOMLEFT"); f.fill:SetWidth(220)
        f.text = f:CreateFontString(nil, "OVERLAY")
        f.text:SetFont(fontPath, 13, "OUTLINE"); f.text:SetPoint("CENTER")
        f:SetScript("OnUpdate", function(s)
            if not lustEnd then s:Hide(); return end
            local left = lustEnd - GetTime()
            if left <= 0 then lustEnd = nil; s:Hide(); return end
            s.fill:SetWidth(math.max(1, 220 * left / LUST_DURATION))
            s.text:SetText(("블러드  %.1f"):format(left))
        end)
        bar = f
        return f
    end

    local function StartBar(duration)
        if not On("lustBar", true) then return end
        local f = BuildBar()
        RestorePos(f, "lustPos", "TOP", "TOP", 0, -220)
        lustEnd = GetTime() + (duration or LUST_DURATION)
        f:Show()
        if On("paSound", true) then Sound(K.IG_QUEST_LIST_COMPLETE or 878) end
    end

    local function ReadExp(aura)
        local ok, exp = pcall(function() return aura.expirationTime end)
        if ok and type(exp) == "number" and not Secret(exp) and exp > 0 then return exp end
        return nil
    end

    local function PlayerAura(id)
        if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return nil, true end
        local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
        if not ok then return nil, true end
        return a, false
    end

    local function ReadyAlert()
        if On("lustClassOnly", true) then
            local _, class = UnitClass("player")
            if not LUST_CLASS[class] then return end
        end
        if not IsInGroup() then return end
        Center("블러드 다시 사용 가능!")
        if On("paSound", true) then Sound(K.READY_CHECK or 8960) end
    end

    local function Poll()
        if not On("lustReady", true) and not On("lustBar", true) then return end
        if not IsInGroup() and not satedPresent and not lustEnd then return end -- 혼자이고 진행 중인 게 없으면 조회 생략
        pollCount = pollCount + 1
        local now = GetTime()
        local anySated, satedExp, blocked = false, nil, false
        for _, id in ipairs(SATED) do
            local a, b = PlayerAura(id)
            if b then blocked = true end
            if a then anySated = true; satedExp = ReadExp(a) or satedExp end
        end
        local lustFound
        for _, id in ipairs(LUST) do
            local a = PlayerAura(id)
            if a then lustFound = a; break end
        end

        -- 블러드 시작: 버프가 읽히면 그 시점, 안 읽히면 포만 디버프가 새로 생긴 순간을 신호로 사용
        if lustFound and not lustEnd then
            local exp = ReadExp(lustFound)
            StartBar(exp and math.max(1, exp - now) or LUST_DURATION)
        end
        if anySated and not satedPresent then
            satedPresent, satedStart, satedAlerted = true, now, false
            local fresh = (satedExp and (satedExp - now) > 570) or (not satedExp and pollCount > 3 and now - enteredAt > 8)
            if fresh and not lustEnd and not lustFound then StartBar(LUST_DURATION) end
        end

        -- 블러드 재사용 가능: 포만 디버프가 사라졌을 때(전투 중에는 오라가 가려질 수 있어 전투 밖이거나 만료 시각이 확인될 때만),
        -- 또는 오라를 전혀 못 읽는 경우를 대비한 600초 대체 타이머
        if satedPresent and not satedAlerted then
            local ended = (not anySated and not blocked and (not InCombatLockdown() or (satedExp and now >= satedExp - 0.5)))
                or (now - (satedStart or now) >= SATED_DURATION + 3)
            if ended then
                satedPresent, satedAlerted = false, true
                if On("lustReady", true) then ReadyAlert() end
            end
        end
    end

    local function OnCast(unit, spellID)
        if Secret(spellID) or not spellID or not LUST_SET[spellID] then return end
        if type(unit) ~= "string" or Secret(unit) then return end
        if not (unit == "player" or unit:find("^party") or unit:find("^raid")) then return end
        if not lustEnd then StartBar(LUST_DURATION) end
    end

    function SGSX.TestLust()
        StartBar(LUST_DURATION)
        Center("블러드 다시 사용 가능!")
    end

    ------------------------------------------------------------------
    -- 이벤트 / 슬래시
    ------------------------------------------------------------------
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "LFG_LIST_APPLICANT_LIST_UPDATED", "LFG_LIST_APPLICATION_STATUS_UPDATED",
        "INSPECT_READY", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    SGSX.partyEv = ev -- 순간이동 팝업이 뜰 때만 SPELL_UPDATE_COOLDOWN 을 받도록 팝업 쪽에서 등록/해제함
    local ticker
    -- 블러드 기능이 하나라도 켜져 있을 때만 시전 이벤트/타이머를 씀 (끄면 완전히 멈춤)
    function SGSX.ApplyLustState()
        if On("lustReady", true) or On("lustBar", true) then
            pcall(ev.RegisterEvent, ev, "UNIT_SPELLCAST_SUCCEEDED")
            if not ticker then ticker = C_Timer.NewTicker(1, function() pcall(Poll) end) end
        else
            pcall(ev.UnregisterEvent, ev, "UNIT_SPELLCAST_SUCCEEDED")
            if ticker then ticker:Cancel(); ticker = nil end
        end
    end
    ev:SetScript("OnEvent", function(self, event, a1, a2, a3)
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            OnCast(a1, a3)
        elseif event == "GROUP_ROSTER_UPDATE" then
            OnRoster()
            OnRosterSummary()
        elseif event == "LFG_LIST_APPLICANT_LIST_UPDATED" then
            if a1 and On("paApplicant", true) then Ping("applicant") end
        elseif event == "LFG_LIST_APPLICATION_STATUS_UPDATED" then
            pcall(OnAppStatus, a1, a2)
        elseif event == "INSPECT_READY" then
            pcall(OnInspectReady, a1)
        elseif event == "SPELL_UPDATE_COOLDOWN" then
            UpdateTeleportCooldown()
        elseif event == "PLAYER_REGEN_ENABLED" then
            if pendingTp then
                local p = pendingTp
                pendingTp = nil
                if tp and tp:IsShown() then ApplyTeleport(p.name, p.id) end
            end
        elseif event == "PLAYER_ENTERING_WORLD" then
            enteredAt = GetTime()
            lastCount = IsInGroup() and GetNumGroupMembers() or 0
            local inInst, typ = IsInInstance()
            if inInst and typ == "party" and SGSX.HideTeleport then SGSX.HideTeleport() end -- 던전에 들어오면 팝업 닫기
            SGSX.ApplyLustState()
        end
    end)

    local prevSlash = SGSX.Slash
    function SGSX.Slash(cmd, arg)
        if cmd == "tp" or cmd == "순간이동" then
            local name = (arg and arg ~= "") and arg or nil
            if not name and C_ChallengeMode and C_ChallengeMode.GetMapTable then
                local okM, maps = pcall(C_ChallengeMode.GetMapTable)
                if okM and maps and maps[1] then
                    local okN, nm = pcall(C_ChallengeMode.GetMapUIInfo, maps[1])
                    if okN then name = nm end
                end
            end
            if name then SGSX.ShowTeleport(name) else Say("/hb tp 던전이름  -- 순간이동 팝업 미리보기") end
            return true
        end
        if cmd == "full" or cmd == "풀파티" then
            SGSX.TestFull()
            return true
        end
        if cmd == "lust" or cmd == "블러드" then
            SGSX.TestLust()
            Say("블러드 바/알림 미리보기입니다. Shift+드래그로 바 위치를 옮길 수 있습니다.")
            return true
        end
        return prevSlash and prevSlash(cmd, arg) or false
    end
end


-- ===== 시즌 자원 패널 (캐릭터창 옆, 창이 열릴 때만 표시) =====
-- 배치: 위쪽에 "용맹석 / 문장" 류를 한 줄에 하나씩 세로로, 그 아래에 나머지 시즌 자원을 2열로.
--   각 줄 = [아이콘] 이름 : 수량  (이름 길이에 맞춰 열 폭 자동 조정)
-- 한밤 1시즌 자원만 표시한다. 시즌 헤더, 명시된 통화명, 보충 ID를 기준으로 통화를 모은다.
-- 표시 여부와 글자 크기는 설정창에서 조절한다.
-- 위치: 기본 캐릭터창(CharacterFrame) 오른쪽에 붙어서 그 창이 열릴 때만 보임. 다른 창에 붙이려면 /hb seasonframe.
local SEASON_TOP_ROW_H = 28
local SEASON_GRID_ROW_H = 26
local SEASON_TOP_PATTERNS = { "용맹석", "문장", "Crest", "Valorstone" }
local SEASON_DEFAULT_EXTRA = {
    "공허불빛 이회토", "공허빛 말암돌", "둔둔의 조각", "둥둥의 파편",
    "공허핵", "혼돈의 공허핵", "비전력", "차오르는 비전력",
    "이슬 머금은 마나 결정", "고통의 잔재", "광휘의 불꽃",
}

-- 한밤 1시즌에서 표시할 통화 ID
local SEASON_CURRENCY_IDS = {
    midnight = { 2803, 3028, 3310, 3356, 3378 }, -- 지하의 주화, 복원된 금고 열쇠, 금고 열쇠 파편, 정순한 마나 수정, 새벽빛 마나용제
}
local SEASON_ITEM_IDS = {} -- 가방 아이템으로 따로 보여줄 것이 있으면 여기에 (현재 없음)
local SEASON_CURRENCY_NAMES = {
    midnight = {
        "공허불빛 이회토", "공허빛 말암돌", "둔둔의 조각", "둥둥의 파편",
        "장인 약초채집사의 기개", "금고 열쇠 파편", "복원된 금고 열쇠", "새벽빛 마나용제",
        "혼돈의 공허핵", "성운의 공허핵", "공허핵", "정순한 마나 수정", "지하의 주화",
        "모험가 여명의 문장", "역전의 여명의 문장", "용사 여명의 문장",
        "영웅 여명의 문장", "신화 여명의 문장", "광휘의 불꽃", "이슬 머금은 마나 결정",
        "차오르는 비전력", "고통의 잔재",
        -- 구버전/다른 서버 번역 별칭도 유지
        "모험가 여명문장", "노련가 여명문장", "챔피언 여명문장", "영웅 여명문장", "신화 여명문장",
    },
}

local seasonFrame, seasonEvents
local seasonTop, seasonGrid -- 통화 ID 목록 (위쪽 세로 목록 / 아래 2열)
local seasonViews = { midnight = { top = {}, grid = {} } }
local activeSeasonView = "midnight"
local RefreshSeasonPanel
local seasonRefreshPending = false
local seasonHooked = {}
local seasonScanToken = 0

local function FormatNumber(n)
    local str = tostring(math.floor((n or 0) + 0.5))
    local rev = str:reverse()
    rev = rev:gsub("(%d%d%d)", "%1,")
    str = rev:reverse()
    if str:sub(1, 1) == "," then str = str:sub(2) end
    return str
end

local function NameMatchesAny(name, list)
    if not name then return false end
    for _, pat in ipairs(list) do
        if name:find(pat, 1, true) then return true end
    end
    return false
end

local function GetSeasonExtraList()
    return SpecGearSwapDB.seasonExtra or SEASON_DEFAULT_EXTRA
end

local function IsSeasonViewEnabled(viewName)
    local settings = SpecGearSwapDB.seasonViewEnabled
    return not (settings and settings[viewName] == false)
end

-- 통화 탭 전체를 읽어서 분류. 접힌 헤더는 잠깐 모두 펼쳐서 읽고, 끝나면 원래대로 접어둠.
local function ScanSeasonCurrencies()
    if not (C_CurrencyInfo and C_CurrencyInfo.GetCurrencyListSize) then return nil end
    local function size() return C_CurrencyInfo.GetCurrencyListSize() end

    -- 1) 접힌 헤더를 하나씩 펼침 (펼치면 안쪽 헤더가 새로 보일 수 있어서 반복)
    local opened = {}
    for _ = 1, 40 do
        local target
        for i = 1, size() do
            local info = C_CurrencyInfo.GetCurrencyListInfo(i)
            if info and info.isHeader and info.isHeaderExpanded == false then
                target = i
                opened[#opened + 1] = info.name
                break
            end
        end
        if not target then break end
        C_CurrencyInfo.ExpandCurrencyList(target, true)
    end

    -- 2) 전체 읽기. 각 통화가 속한 시즌 헤더도 기록한다.
    local entries, curHeader = {}, nil
    for i = 1, size() do
        local info = C_CurrencyInfo.GetCurrencyListInfo(i)
        if not info then break end
        if info.isHeader then
            curHeader = info.name
        else
            local id = info.currencyID
            if not id then
                local link = C_CurrencyInfo.GetCurrencyListLink(i)
                id = link and C_CurrencyInfo.GetCurrencyIDFromLink(link)
            end
            if id then entries[#entries + 1] = { id = id, name = info.name or "", header = curHeader } end
        end
    end

    -- 3) 원래 접혀 있던 헤더 복구 (나중에 펼친 것부터 거꾸로)
    for k = #opened, 1, -1 do
        for i = 1, size() do
            local info = C_CurrencyInfo.GetCurrencyListInfo(i)
            if info and info.isHeader and info.name == opened[k] and info.isHeaderExpanded ~= false then
                C_CurrencyInfo.ExpandCurrencyList(i, false)
                break
            end
        end
    end

    -- 4) 확장/시즌별 분류. 목록 헤더와 이름/ID를 함께 써서 두 시즌을 독립적으로 구성한다.
    local views = { midnight = { top = {}, grid = {} } }
    local seen = { midnight = {} }
    local function AddToView(viewName, id, name)
        if seen[viewName][id] then return end
        local view = views[viewName]
        if NameMatchesAny(name, SEASON_TOP_PATTERNS) then
            view.top[#view.top + 1] = id
        else
            view.grid[#view.grid + 1] = id
        end
        seen[viewName][id] = true
    end
    local function HeaderSeason(header)
        local h = header or ""
        return tonumber(h:match("(%d+)%s*시즌") or h:match("시즌%s*(%d+)") or h:match("[Ss]eason%s*(%d+)"))
    end
    for _, e in ipairs(entries) do
        local headerSeason = HeaderSeason(e.header)
        if headerSeason == 1 then AddToView("midnight", e.id, e.name) end
        if NameMatchesAny(e.name, GetSeasonExtraList()) and headerSeason == 1 then
            AddToView("midnight", e.id, e.name)
        end
        for viewName, patterns in pairs(SEASON_CURRENCY_NAMES) do
            if NameMatchesAny(e.name, patterns) then AddToView(viewName, e.id, e.name) end
        end
    end
    for viewName, ids in pairs(SEASON_CURRENCY_IDS) do
        for _, id in ipairs(ids) do
            if not seen[viewName][id] then
                local okInfo, info = pcall(C_CurrencyInfo.GetCurrencyInfo, id)
                if not okInfo then info = nil end
                if info then
                    AddToView(viewName, id, info.name)
                end
            end
        end
    end
    for viewName, ids in pairs(SEASON_ITEM_IDS) do
        for _, id in ipairs(ids) do
            local itemName = GetItemInfo(id) or "금고 열쇠 파편"
            AddToView(viewName, -id, itemName)
        end
    end
    return views
end

local function SeasonDragStart(fr)
    if not fr.docked and IsShiftKeyDown() then fr:StartMoving() end
end
local function SeasonDragStop(fr)
    fr:StopMovingOrSizing()
    if not fr.docked then
        local point, _, relPoint, x, y = fr:GetPoint()
        SpecGearSwapDB.seasonPos = { point = point, relPoint = relPoint, x = x, y = y }
    end
end

local function EnsureSeasonFrame()
    if seasonFrame then return end
    local fontPath = select(1, GameFontNormal:GetFont())
    local fr = CreateFrame("Frame", "HanbamSeasonFrame", UIParent)
    fr:SetFrameStrata("HIGH")
    fr:SetMovable(true)
    fr:SetClampedToScreen(true)
    fr:EnableMouse(true)
    fr:RegisterForDrag("LeftButton")
    fr.fontPath = fontPath
    fr.cells = {}
    fr.tabs = {}
    local function MakeSeasonTab(key, label, x)
        local btn = CreateFrame("Button", nil, fr)
        btn:SetSize(108, 24)
        btn:SetPoint("TOPLEFT", fr, "TOPLEFT", x, 0)
        btn.text = btn:CreateFontString(nil, "OVERLAY")
        btn.text:SetFont(fontPath, 13, "OUTLINE")
        btn.text:SetAllPoints()
        btn.text:SetText(label)
        btn:SetScript("OnClick", function()
            activeSeasonView = key
            local view = seasonViews[key] or { top = {}, grid = {} }
            seasonTop, seasonGrid = view.top, view.grid
            for tabKey, tab in pairs(fr.tabs) do
                tab.text:SetTextColor(tabKey == key and 1 or 0.65, tabKey == key and 0.82 or 0.65, tabKey == key and 0 or 0.65)
            end
            if RefreshSeasonPanel then RefreshSeasonPanel() end
        end)
        fr.tabs[key] = btn
    end
    MakeSeasonTab("midnight", "한밤 1시즌", 0)
    fr.tabs.midnight.text:SetTextColor(1, 0.82, 0)
    fr:SetScript("OnDragStart", SeasonDragStart)
    fr:SetScript("OnDragStop", SeasonDragStop)
    seasonFrame = fr
end

local function GetSeasonCell(i)
    local c = seasonFrame.cells[i]
    if not c then
        c = CreateFrame("Frame", nil, seasonFrame)
        c:EnableMouse(true)
        c:RegisterForDrag("LeftButton") -- 칸 위에서 잡아도 패널이 같이 움직이게(자유 위치일 때)
        c:SetScript("OnDragStart", function() SeasonDragStart(seasonFrame) end)
        c:SetScript("OnDragStop", function() SeasonDragStop(seasonFrame) end)
        c.icon = c:CreateTexture(nil, "ARTWORK")
        c.icon:SetPoint("LEFT", 0, 0)
        c.text = c:CreateFontString(nil, "OVERLAY")
        c.text:SetFont(seasonFrame.fontPath, 14, "OUTLINE")
        c.text:SetPoint("LEFT", c.icon, "RIGHT", 6, 0)
        c:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if self.itemID then
                if GameTooltip.SetItemByID then
                    GameTooltip:SetItemByID(self.itemID)
                else
                    GameTooltip:SetText(GetItemInfo(self.itemID) or "금고 열쇠 파편")
                end
            elseif self.currencyID then
                local ok = GameTooltip.SetCurrencyByID and pcall(GameTooltip.SetCurrencyByID, GameTooltip, self.currencyID)
                if not ok then
                    local info = C_CurrencyInfo.GetCurrencyInfo(self.currencyID)
                    GameTooltip:SetText(info and info.name or tostring(self.currencyID))
                end
            end
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", function() GameTooltip:Hide() end)
        seasonFrame.cells[i] = c
    end
    return c
end

-- 칸 하나를 채우고 필요한 폭을 돌려줌: [아이콘] 이름 : 수량
-- 색: 평소엔 통화 등급색, 0개면 회색, 최대치면 주황
local function FillSeasonCell(c, id, iconSize)
    local sizes = SpecGearSwapDB.seasonFontSize or {}
    c.text:SetFont(seasonFrame.fontPath, sizes[activeSeasonView] or 14, "OUTLINE")
    c.icon:SetSize(iconSize, iconSize)
    local isItem = id < 0
    local lookupID = math.abs(id)
    if isItem then
        c.itemID, c.currencyID = lookupID, nil
    else
        c.itemID, c.currencyID = nil, lookupID
    end
    local info
    if isItem then
        local itemName, _, quality, _, _, _, _, _, _, icon = GetItemInfo(lookupID)
        info = {
            name = itemName or "금고 열쇠 파편",
            quality = quality,
            iconFileID = (GetItemIcon and GetItemIcon(lookupID)) or icon,
            quantity = GetItemCount(lookupID) or 0,
        }
    else
        info = C_CurrencyInfo.GetCurrencyInfo(lookupID)
    end
    if not info then
        c.text:SetText(tostring(lookupID))
        return iconSize + 6 + (c.text:GetStringWidth() or 0)
    end
    c.icon:SetTexture(info.iconFileID)
    local q = info.quantity or 0
    local hex = "ffffffff"
    local qc = ITEM_QUALITY_COLORS and info.quality and ITEM_QUALITY_COLORS[info.quality]
    if qc and qc.r then
        hex = ("ff%02x%02x%02x"):format(math.floor(qc.r * 255 + 0.5), math.floor(qc.g * 255 + 0.5), math.floor(qc.b * 255 + 0.5))
    end
    -- 주간 획득량: "(주 n/한도)". 한도를 다 채우면 초록색 (설정창에서 끌 수 있음)
    local weeklyRaw, weeklyDone
    if SpecGearSwapDB.seasonWeekly ~= false and not isItem then
        local wmax, wearned = info.maxWeeklyQuantity or 0, info.quantityEarnedThisWeek or 0
        if wmax > 0 then
            weeklyRaw = ("(주 %s/%s)"):format(FormatNumber(wearned), FormatNumber(wmax))
            weeklyDone = (wearned >= wmax)
        end
    end
    local colorOn = SpecGearSwapDB.seasonWeeklyColor ~= false
    if q == 0 then
        hex = "ff777777"
    elseif (info.maxQuantity or 0) > 0 and q >= info.maxQuantity then
        hex = "ffff8800"
    end
    if weeklyDone and colorOn then hex = "ff55ff55" end
    local wtxt = ""
    if weeklyRaw then
        wtxt = (" |c%s%s|r"):format((weeklyDone and colorOn) and "ff55ff55" or "ffaaaaaa", weeklyRaw)
    end
    c.text:SetText(("|c%s%s : %s|r%s"):format(hex, info.name or "?", FormatNumber(q), wtxt))
    return iconSize + 6 + (c.text:GetStringWidth() or 0)
end

-- 숫자/이름 갱신 + 배치 (위: 세로 목록, 아래: 2열 — 열 폭은 글자 길이에 맞춰 자동)
RefreshSeasonPanel = function()
    if not seasonFrame or not seasonTop then return end
    local midnightEnabled = IsSeasonViewEnabled("midnight")
    if seasonFrame.tabs then
        seasonFrame.tabs.midnight:SetShown(midnightEnabled)
    end
    if not midnightEnabled then
        for _, c in ipairs(seasonFrame.cells) do c:Hide() end
        seasonFrame:Hide()
        return
    end
    activeSeasonView = "midnight"
    -- 설정창의 '자원 항목'에서 끈 자원은 목록에서 뺌
    local hiddenIDs = SpecGearSwapDB.seasonHidden or {}
    local function VisibleOnly(list)
        local out = {}
        for _, id in ipairs(list) do if not hiddenIDs[id] then out[#out + 1] = id end end
        return out
    end
    local seasonTop, seasonGrid = VisibleOnly(seasonTop), VisibleOnly(seasonGrid)
    local cellIdx = 0
    local maxW = 40

    -- 위쪽: 한 줄에 하나씩
    for i, id in ipairs(seasonTop) do
        cellIdx = cellIdx + 1
        local c = GetSeasonCell(cellIdx)
        local w = FillSeasonCell(c, id, 24)
        c:SetSize(w, SEASON_TOP_ROW_H)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", seasonFrame, "TOPLEFT", 0, -30 - (i - 1) * SEASON_TOP_ROW_H)
        c:Show()
        maxW = math.max(maxW, w)
    end
    local topH = #seasonTop * SEASON_TOP_ROW_H
    local gridTop = 30 + topH + ((#seasonTop > 0 and #seasonGrid > 0) and 10 or 0)

    -- 아래쪽: 2열 (왼쪽 열 폭 = 왼쪽 칸들 중 가장 긴 것 + 간격)
    local gridCells, colW = {}, { 0, 0 }
    for i, id in ipairs(seasonGrid) do
        cellIdx = cellIdx + 1
        local c = GetSeasonCell(cellIdx)
        local w = FillSeasonCell(c, id, 22)
        local col = ((i - 1) % 2) + 1
        colW[col] = math.max(colW[col], w)
        gridCells[i] = { cell = c, col = col, row = math.floor((i - 1) / 2) }
    end
    local col2X = colW[1] + 18
    for _, g in ipairs(gridCells) do
        g.cell:SetSize(colW[g.col], SEASON_GRID_ROW_H)
        g.cell:ClearAllPoints()
        g.cell:SetPoint("TOPLEFT", seasonFrame, "TOPLEFT", (g.col == 1) and 0 or col2X, -(gridTop + g.row * SEASON_GRID_ROW_H))
        g.cell:Show()
    end
    local gridRows = math.ceil(#seasonGrid / 2)
    local gridW = (#seasonGrid > 1) and (col2X + colW[2]) or colW[1]
    maxW = math.max(maxW, gridW)

    for i = cellIdx + 1, #seasonFrame.cells do seasonFrame.cells[i]:Hide() end
    seasonFrame:SetSize(maxW, math.max(30 + SEASON_GRID_ROW_H, gridTop + gridRows * SEASON_GRID_ROW_H))
    seasonFrame:SetAlpha(SpecGearSwapDB.seasonAlpha or 1)
end

-- 붙일 창 이름: 직접 지정한 창 > (지정 안 했으면) 기본 캐릭터창이 있으면 그것 > 없으면 자유 위치
-- seasonAnchor == false 면 일부러 자유 위치로 둔 것
local function ResolveSeasonAnchorName()
    local a = SpecGearSwapDB.seasonAnchor
    if a == false then return nil end
    if type(a) == "string" then return a end
    if _G.CharacterFrame then return "CharacterFrame" end
    return nil
end

-- 표시 여부 동기화: 켜져 있고, (창에 붙어 있다면 그 창이 열려 있을 때만) 보임
local function SyncSeasonVisibility()
    if not seasonFrame then return end
    if SpecGearSwapDB.seasonEnabled ~= true then
        seasonFrame:Hide()
        return
    end
    local anchorName = ResolveSeasonAnchorName()
    local anchor = anchorName and _G[anchorName]
    if anchor and anchor.IsShown then
        seasonFrame:SetShown(anchor:IsShown())
    else
        seasonFrame:Show()
    end
end

local function PlaceSeasonFrame()
    if not seasonFrame then return end
    local anchorName = ResolveSeasonAnchorName()
    local anchor = anchorName and _G[anchorName]
    seasonFrame:ClearAllPoints()
    if anchor and anchor.IsShown then
        seasonFrame.docked = true
        seasonFrame:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, -6)
        if not seasonHooked[anchorName] then
            seasonHooked[anchorName] = true
            anchor:HookScript("OnShow", SyncSeasonVisibility)
            anchor:HookScript("OnHide", SyncSeasonVisibility)
        end
    else
        seasonFrame.docked = false
        local pos = SpecGearSwapDB.seasonPos
        if pos and pos.point then
            seasonFrame:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 0)
        else
            seasonFrame:SetPoint("CENTER", UIParent, "CENTER", 320, 0)
        end
    end
    SyncSeasonVisibility()
end

-- 목록을 다시 읽음. 로그인 직후엔 통화 정보가 아직 안 올라왔을 수 있어서 몇 번 재시도함.
local function RescanSeason(attempt)
    attempt = attempt or 1
    seasonScanToken = seasonScanToken + 1
    local myToken = seasonScanToken
    local okScan, views = pcall(ScanSeasonCurrencies)
    local hasCurrencies = views and (#views.midnight.top + #views.midnight.grid > 0)
    if okScan and hasCurrencies then
        seasonViews = views
        local view = seasonViews[activeSeasonView] or seasonViews.midnight
        seasonTop, seasonGrid = view.top, view.grid
        PlaceSeasonFrame()
        RefreshSeasonPanel()
        -- 통화 목록이 로그인 직후 일부만 채워질 수 있어서
        -- 짧은 간격으로 두 번 더 읽어 최종 목록으로 교체한다.
        if attempt < 3 then
            C_Timer.After(2, function()
                if myToken == seasonScanToken then RescanSeason(attempt + 1) end
            end)
        end
        return
    end
    if attempt < 4 then
        C_Timer.After(3, function()
            if myToken == seasonScanToken then RescanSeason(attempt + 1) end
        end)
    else
        print("|cffff0000[한밤나는한방]|r 통화 탭에서 보여줄 시즌 자원을 찾지 못했습니다. (/hb season 으로 다시 시도, /hb season add 이름 으로 직접 추가)")
    end
end

local function ApplySeasonSettings()
    if SpecGearSwapDB.seasonEnabled == true then
        EnsureSeasonFrame()
        if not seasonEvents then
            seasonEvents = CreateFrame("Frame")
            seasonEvents:SetScript("OnEvent", function()
                -- 통화 변동 이벤트는 자주 오니까 0.5초 묶어서 한 번만 갱신
                if seasonRefreshPending then return end
                seasonRefreshPending = true
                C_Timer.After(0.5, function()
                    seasonRefreshPending = false
                    RefreshSeasonPanel()
                end)
            end)
        end
        seasonEvents:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
        PlaceSeasonFrame()
        local hasCachedCurrencies = seasonTop and (#seasonTop > 0 or #seasonGrid > 0)
        if hasCachedCurrencies then
            RefreshSeasonPanel()
        else
            RescanSeason()
        end
    else
        if seasonEvents then seasonEvents:UnregisterEvent("CURRENCY_DISPLAY_UPDATE") end
        if seasonFrame then seasonFrame:Hide() end
    end
end

-- ===== 설정 창 (직접 그린 창: 왼쪽 분류 / 오른쪽 설정) =====
-- 게임 기본 설정 목록의 한밤나는한방 에는 설명과 "설정 열기" 버튼만 두고, 실제 설정은 이 창에서 바꿈.
-- 열기: /hb options (또는 /hb config, /hb 설정). 값은 바꾸는 즉시 적용/저장됨.
local OpenSettings, ToggleSettings
local optionsOK, optionsErr = pcall(function()
    local fontPath = select(1, GameFontNormal:GetFont())
    local ACCENT = { 0.95, 0.68, 0.20 }  -- 포인트 색(호박색)
    local TEXT   = { 0.92, 0.92, 0.92 }
    local SUB    = { 0.60, 0.62, 0.66 }
    local OFFCOL = { 0.27, 0.28, 0.31 }
    local CW = 560                        -- 오른쪽 내용 영역 폭
    local refreshing = false              -- 창을 열며 값을 채우는 동안엔 저장값을 덮어쓰지 않기 위한 플래그
    local controls = {}                   -- 값을 다시 채울 컨트롤 목록

    local function Rect(parent, layer, r, g, b, a)
        local t = parent:CreateTexture(nil, layer)
        t:SetColorTexture(r, g, b, a or 1)
        return t
    end
    local function Text(parent, size, color, outline)
        local f = parent:CreateFontString(nil, "OVERLAY")
        f:SetFont(fontPath, size, outline and "OUTLINE" or "")
        f:SetTextColor(color[1], color[2], color[3])
        f:SetJustifyH("LEFT")
        return f
    end
    local function Round(v, step)
        v = math.floor(v / step + 0.5) * step
        return tonumber(("%.3f"):format(v))
    end

    ---------------------------------------------------------------- 창 본체
    local win = CreateFrame("Frame", "HanbamSettings", UIParent)
    win:SetSize(780, 540)
    win:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    win:SetFrameStrata("FULLSCREEN_DIALOG")
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:Hide()
    Rect(win, "BACKGROUND", 0.075, 0.08, 0.09, 0.97):SetAllPoints()
    -- 테두리 1px (포인트 색, 은은하게)
    local bt = Rect(win, "BORDER", ACCENT[1], ACCENT[2], ACCENT[3], 0.55)
    bt:SetPoint("TOPLEFT"); bt:SetPoint("TOPRIGHT"); bt:SetHeight(1)
    local bb = Rect(win, "BORDER", ACCENT[1], ACCENT[2], ACCENT[3], 0.55)
    bb:SetPoint("BOTTOMLEFT"); bb:SetPoint("BOTTOMRIGHT"); bb:SetHeight(1)
    local bl = Rect(win, "BORDER", ACCENT[1], ACCENT[2], ACCENT[3], 0.55)
    bl:SetPoint("TOPLEFT"); bl:SetPoint("BOTTOMLEFT"); bl:SetWidth(1)
    local br = Rect(win, "BORDER", ACCENT[1], ACCENT[2], ACCENT[3], 0.55)
    br:SetPoint("TOPRIGHT"); br:SetPoint("BOTTOMRIGHT"); br:SetWidth(1)
    if UISpecialFrames then table.insert(UISpecialFrames, "HanbamSettings") end -- ESC로 닫기

    -- 제목줄 (여기를 잡고 끌면 창 이동)
    local bar = CreateFrame("Frame", nil, win)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(40)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() win:StartMoving() end)
    bar:SetScript("OnDragStop", function() win:StopMovingOrSizing() end)
    Rect(bar, "BACKGROUND", 0.11, 0.115, 0.13, 1):SetAllPoints()
    local title = Text(bar, 17, ACCENT, true)
    title:SetPoint("LEFT", 16, 0)
    title:SetText("한밤나는한방")
    local sub = Text(bar, 13, SUB)
    sub:SetPoint("LEFT", title, "RIGHT", 10, -1)
    sub:SetText("설정")
    local verFs = Text(bar, 12, SUB)
    verFs:SetPoint("RIGHT", -52, 0)
    local function VersionText()
        local v
        if C_AddOns and C_AddOns.GetAddOnMetadata then v = C_AddOns.GetAddOnMetadata("HanbamNaneunHanbang", "Version")
        elseif GetAddOnMetadata then v = GetAddOnMetadata("HanbamNaneunHanbang", "Version") end
        return v or "?"
    end
    verFs:SetText("v" .. VersionText())

    local closeBtn = CreateFrame("Button", "HanbamSettingsClose", bar)
    closeBtn:SetSize(40, 40)
    closeBtn:SetPoint("RIGHT", 0, 0)
    local closeHl = Rect(closeBtn, "BACKGROUND", 0.8, 0.2, 0.2, 0)
    closeHl:SetAllPoints()
    local closeX = Text(closeBtn, 18, TEXT, true)
    closeX:SetPoint("CENTER", 0, 0)
    closeX:SetText("X")
    closeBtn:SetScript("OnEnter", function() closeHl:SetColorTexture(0.8, 0.2, 0.2, 0.9) end)
    closeBtn:SetScript("OnLeave", function() closeHl:SetColorTexture(0.8, 0.2, 0.2, 0) end)
    closeBtn:SetScript("OnClick", function() win:Hide() end)

    -- 왼쪽 분류 메뉴
    local side = CreateFrame("Frame", nil, win)
    side:SetPoint("TOPLEFT", 1, -41)
    side:SetPoint("BOTTOMLEFT", 1, 1)
    side:SetWidth(170)
    Rect(side, "BACKGROUND", 0.05, 0.055, 0.062, 1):SetAllPoints()

    local pages, tabs = {}, {}
    local CATS = { "일반", "표시", "시즌 자원", "자원 항목", "주간 정보", "로드아웃", "캐릭터·검색", "파티 알림", "검사·블러드", "기능 안내", "정보" }
    local selected = 1

    local function Refresh()
        refreshing = true
        for _, c in ipairs(controls) do c.refresh() end
        refreshing = false
    end

    local function SelectCategory(i)
        selected = i
        for k, pg in ipairs(pages) do pg:SetShown(k == i) end
        for k, t in ipairs(tabs) do
            local on = (k == i)
            t.accent:SetShown(on)
            t.bg:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], on and 0.14 or 0)
            t.fs:SetTextColor(on and ACCENT[1] or TEXT[1], on and ACCENT[2] or TEXT[2], on and ACCENT[3] or TEXT[3])
        end
    end

    for i, name in ipairs(CATS) do
        local t = CreateFrame("Button", "HanbamSettingsTab" .. i, side)
        t:SetSize(170, 40)
        t:SetPoint("TOPLEFT", 0, -(10 + (i - 1) * 42))
        t.bg = Rect(t, "BACKGROUND", ACCENT[1], ACCENT[2], ACCENT[3], 0)
        t.bg:SetAllPoints()
        t.accent = Rect(t, "ARTWORK", ACCENT[1], ACCENT[2], ACCENT[3], 1)
        t.accent:SetPoint("TOPLEFT"); t.accent:SetPoint("BOTTOMLEFT"); t.accent:SetWidth(3)
        t.fs = Text(t, 14, TEXT)
        t.fs:SetPoint("LEFT", 20, 0)
        t.fs:SetText(name)
        local hl = Rect(t, "HIGHLIGHT", 1, 1, 1, 0.06)
        hl:SetAllPoints()
        t:SetScript("OnClick", function() SelectCategory(i) end)
        tabs[i] = t

        local pg = CreateFrame("Frame", "HanbamSettingsPage" .. i, win)
        pg:SetPoint("TOPLEFT", 170 + 30, -(41 + 22))
        pg:SetSize(CW, 440)
        pg:Hide()
        pg.y = 0
        pages[i] = pg
    end

    ---------------------------------------------------------------- 컨트롤 만들기
    local function AddHeading(pg, text)
        local fs = Text(pg, 15, ACCENT)
        fs:SetPoint("TOPLEFT", 0, -pg.y)
        fs:SetText(text)
        local line = Rect(pg, "ARTWORK", 1, 1, 1, 0.09)
        line:SetPoint("TOPLEFT", 0, -(pg.y + 24))
        line:SetSize(CW, 1)
        pg.y = pg.y + 34
    end

    local function AddToggle(pg, key, label, desc, get, set)
        local row = CreateFrame("Button", "HanbamCfg_" .. key, pg)
        row:SetSize(CW, 46)
        row:SetPoint("TOPLEFT", 0, -pg.y)
        local hl = Rect(row, "HIGHLIGHT", 1, 1, 1, 0.04)
        hl:SetAllPoints()
        local l = Text(row, 14, TEXT)
        l:SetPoint("TOPLEFT", 8, -7)
        l:SetText(label)
        if desc then
            local d = Text(row, 11, SUB)
            d:SetPoint("TOPLEFT", 8, -26)
            d:SetText(desc)
        end
        -- 오른쪽 스위치
        local track = Rect(row, "ARTWORK", OFFCOL[1], OFFCOL[2], OFFCOL[3], 1)
        track:SetSize(42, 20)
        track:SetPoint("RIGHT", -10, 0)
        local knob = Rect(row, "OVERLAY", 0.95, 0.95, 0.95, 1)
        knob:SetSize(16, 16)
        local ctl = { row = row }
        local state = false
        local function Draw(v)
            state = v and true or false
            if state then track:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
            else track:SetColorTexture(OFFCOL[1], OFFCOL[2], OFFCOL[3], 1) end
            knob:ClearAllPoints()
            knob:SetPoint("LEFT", track, "LEFT", state and 24 or 2, 0)
        end
        row.IsOn = function() return state end
        row:SetScript("OnClick", function()
            if refreshing then return end
            Draw(not state)
            set(state)
        end)
        ctl.refresh = function() Draw(get()) end
        controls[#controls + 1] = ctl
        pg.y = pg.y + 46
        return ctl
    end

    local function AddSlider(pg, key, label, minV, maxV, step, fmt, get, set)
        local row = CreateFrame("Frame", nil, pg)
        row:SetSize(CW, 58)
        row:SetPoint("TOPLEFT", 0, -pg.y)
        local l = Text(row, 14, TEXT)
        l:SetPoint("TOPLEFT", 8, -7)
        l:SetText(label)
        local val = Text(row, 14, ACCENT, true)
        val:SetPoint("TOPRIGHT", -10, -7)
        val:SetJustifyH("RIGHT")

        local slider = CreateFrame("Slider", "HanbamCfg_" .. key, row)
        slider:SetOrientation("HORIZONTAL")
        slider:SetSize(CW - 20, 18)
        slider:SetPoint("TOPLEFT", 8, -30)
        local track = Rect(slider, "BACKGROUND", OFFCOL[1], OFFCOL[2], OFFCOL[3], 1)
        track:SetPoint("LEFT", 0, 0); track:SetPoint("RIGHT", 0, 0); track:SetHeight(4)
        local fill = Rect(slider, "ARTWORK", ACCENT[1], ACCENT[2], ACCENT[3], 1)
        fill:SetPoint("LEFT", 0, 0); fill:SetHeight(4)
        slider:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
        local thumb = slider:GetThumbTexture()
        if thumb then
            thumb:SetSize(10, 18)
            thumb:SetVertexColor(0.97, 0.97, 0.97)
        end
        slider:SetMinMaxValues(minV, maxV)
        slider:SetValueStep(step)
        if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end

        local function Visual(v)
            val:SetText(fmt:format(v))
            local pct = (maxV > minV) and ((v - minV) / (maxV - minV)) or 0
            fill:SetWidth(math.max(1, (CW - 20) * math.min(1, math.max(0, pct))))
        end
        slider:SetScript("OnValueChanged", function(self, value)
            value = Round(value, step)
            Visual(value)
            if refreshing then return end
            set(value)
        end)
        local ctl = { row = row, slider = slider }
        ctl.refresh = function()
            local v = get()
            slider:SetValue(v)
            Visual(v) -- 값이 안 바뀌어서 OnValueChanged가 안 불려도 글자는 맞춰줌
        end
        controls[#controls + 1] = ctl
        pg.y = pg.y + 58
        return ctl
    end

    local function AddButton(pg, key, text, w, onClick)
        local b = CreateFrame("Button", "HanbamCfg_" .. key, pg)
        b:SetSize(w, 30)
        b:SetPoint("TOPLEFT", 8, -pg.y)
        Rect(b, "BACKGROUND", 0.16, 0.17, 0.19, 1):SetAllPoints()
        local hl = Rect(b, "HIGHLIGHT", ACCENT[1], ACCENT[2], ACCENT[3], 0.18)
        hl:SetAllPoints()
        local fs = Text(b, 13, TEXT)
        fs:SetPoint("CENTER", 0, 0)
        fs:SetJustifyH("CENTER")
        fs:SetText(text)
        b:SetScript("OnClick", onClick)
        pg.y = pg.y + 40
        return b
    end

    local function AddNote(pg, text, height)
        local fs = Text(pg, 12, SUB)
        fs:SetPoint("TOPLEFT", 8, -pg.y)
        fs:SetWidth(CW - 16)
        fs:SetJustifyH("LEFT")
        fs:SetText(text)
        pg.y = pg.y + (height or 22)
        return fs
    end

    local DB = function() return SpecGearSwapDB end

    ---------------------------------------------------------------- 1. 일반
    do
        local pg = pages[1]
        AddHeading(pg, "장비 · 특성 전환")
        AddSlider(pg, "applyDelay", "적용 대기시간", 0, 10, 0.1, "%.1f초",
            function() return DB().applyDelay or 5.3 end,
            function(v) DB().applyDelay = v end)
        AddToggle(pg, "popupText", "전환 문구 표시", "전환할 때 화면 중앙에 스펙·장비·특성을 띄웁니다",
            function() return DB().popupTextEnabled ~= false end,
            function(v) DB().popupTextEnabled = v end)
        AddSlider(pg, "popupDuration", "문구 유지 시간", 1, 8, 0.5, "%.1f초",
            function() return DB().popupDuration or 3.5 end,
            function(v) DB().popupDuration = v; hold:SetDuration(v) end)
        pg.y = pg.y + 8
        AddHeading(pg, "던전 · 레이드")
        AddToggle(pg, "roleSuggest", "역할에 맞는 스펙 제안", "던전·레이드에서 맡은 역할과 다르면 스펙을 바꿀지 물어봅니다",
            function() return DB().roleSuggestEnabled ~= false end,
            function(v) DB().roleSuggestEnabled = v end)
    end

    ---------------------------------------------------------------- 2. 표시
    do
        local pg = pages[2]
        AddHeading(pg, "미니맵 버튼")
        AddSlider(pg, "btnScale", "버튼 크기", 0.5, 2.5, 0.1, "%.1f배",
            function() return DB().btnScale or 1 end,
            function(v) if ApplyMinimapScale then ApplyMinimapScale(v) else DB().btnScale = v end end)
        AddToggle(pg, "infoHorizontal", "정보를 가로로 표시", "끄면 스펙·영웅특성 정보를 세로로 보여줍니다",
            function() return DB().infoHorizontal == true end,
            function(v) DB().infoHorizontal = v; if UpdateMinimapDisplay then UpdateMinimapDisplay() end end)
        pg.y = pg.y + 8
        AddHeading(pg, "FPS · 핑")
        AddToggle(pg, "perf", "FPS / 핑 표시", "Shift를 누른 채 드래그하면 위치를 옮길 수 있습니다",
            function() return DB().perfEnabled == true end,
            function(v) DB().perfEnabled = v; ApplyPerfSettings() end)
        AddToggle(pg, "perfTip", "마우스를 올리면 정보 표시", "서버 시간, 새로고침, 금고·쐐기 기록, 던전 귀속 정보를 보여줍니다",
            function() return DB().perfTooltipEnabled ~= false end,
            function(v) DB().perfTooltipEnabled = v end)
        pg.y = pg.y + 8
        AddHeading(pg, "길드")
        AddToggle(pg, "guild", "길드원 접속 수 표시", "마우스를 올리면 접속자 목록, Shift+드래그로 위치 이동",
            function() return DB().guildEnabled == true end,
            function(v) DB().guildEnabled = v; ApplyGuildSettings() end)
        AddToggle(pg, "guildAttach", "FPS / 핑 옆에 붙이기", "켜면 FPS/핑 오른쪽에 자석처럼 붙어서 같이 움직입니다. 끄면 따로 둡니다",
            function() return DB().guildAttach == true end,
            function(v) DB().guildAttach = v; if PlaceGuildFrame then PlaceGuildFrame() end end)
    end

    ---------------------------------------------------------------- 3. 시즌 자원
    do
        local pg = pages[3]
        AddHeading(pg, "시즌 자원 패널")
        AddToggle(pg, "season", "시즌 자원 표시", "캐릭터창 옆에, 창이 열려 있을 때만 보여줍니다",
            function() return DB().seasonEnabled == true end,
            function(v) DB().seasonEnabled = v; ApplySeasonSettings() end)
        pg.y = pg.y + 8
        local function SeasonSection(headingText, keyName)
            AddHeading(pg, headingText)
            AddToggle(pg, keyName .. "View", "탭 표시", nil,
                function() local t = DB().seasonViewEnabled or {}; return t[keyName] ~= false end,
                function(v)
                    DB().seasonViewEnabled = DB().seasonViewEnabled or {}
                    DB().seasonViewEnabled[keyName] = v
                    ApplySeasonSettings()
                end)
            AddSlider(pg, keyName .. "Font", "글자 크기", 10, 24, 1, "%d",
                function() local t = DB().seasonFontSize or {}; return t[keyName] or 14 end,
                function(v)
                    DB().seasonFontSize = DB().seasonFontSize or {}
                    DB().seasonFontSize[keyName] = v
                    if activeSeasonView == keyName and RefreshSeasonPanel then RefreshSeasonPanel() end
                end)
        end
        SeasonSection("한밤 1시즌", "midnight")
        pg.y = pg.y + 8
        AddHeading(pg, "표시 꾸미기")
        AddSlider(pg, "seasonAlpha", "패널 투명도", 0.2, 1, 0.05, "%.2f",
            function() return DB().seasonAlpha or 1 end,
            function(v) DB().seasonAlpha = v; if RefreshSeasonPanel then RefreshSeasonPanel() end end)
        AddToggle(pg, "seasonWeekly", "주간 획득량 표시", "이름 : 수량 옆에 (주 n/한도)를 붙입니다",
            function() return DB().seasonWeekly ~= false end,
            function(v) DB().seasonWeekly = v; if RefreshSeasonPanel then RefreshSeasonPanel() end end)
        AddToggle(pg, "seasonWeeklyColor", "주간 한도 도달 색상", "주간 한도를 다 채운 자원은 초록색으로 표시합니다",
            function() return DB().seasonWeeklyColor ~= false end,
            function(v) DB().seasonWeeklyColor = v; if RefreshSeasonPanel then RefreshSeasonPanel() end end)
    end

    ---------------------------------------------------------------- 4. 자원 항목
    do
        local pg = pages[4]
        AddHeading(pg, "표시할 시즌 자원")
        AddNote(pg, "체크를 끄면 그 자원이 시즌 자원 패널에서 빠집니다. 목록은 시즌 자원 패널이 한 번 읽힌 뒤에 채워집니다.", 36)
        local baseY = pg.y
        local empty = Text(pg, 12, SUB)
        empty:SetPoint("TOPLEFT", 8, -baseY)
        empty:SetText("아직 읽힌 자원이 없습니다. '시즌 자원' 탭에서 표시를 켜고 캐릭터창을 한 번 열어주세요.")
        local checks = {}
        local function ResInfo(id)
            if id < 0 then
                local nm = GetItemInfo(-id)
                return nm or "금고 열쇠 파편", (GetItemIcon and GetItemIcon(-id))
            end
            local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, id)
            if ok and info then return info.name or tostring(id), info.iconFileID end
            return tostring(id), nil
        end
        local function Build()
            local ids = {}
            for _, id in ipairs(seasonTop or {}) do ids[#ids + 1] = id end
            for _, id in ipairs(seasonGrid or {}) do ids[#ids + 1] = id end
            empty:SetShown(#ids == 0)
            local hidden = DB().seasonHidden or {}
            local half = CW / 2
            for i, id in ipairs(ids) do
                local b = checks[i]
                if not b then
                    b = CreateFrame("Button", nil, pg)
                    b:SetSize(half - 8, 28)
                    local hl = Rect(b, "HIGHLIGHT", 1, 1, 1, 0.04); hl:SetAllPoints()
                    b.box = Rect(b, "ARTWORK", OFFCOL[1], OFFCOL[2], OFFCOL[3], 1)
                    b.box:SetSize(18, 18); b.box:SetPoint("LEFT", 6, 0)
                    b.mark = Rect(b, "OVERLAY", ACCENT[1], ACCENT[2], ACCENT[3], 1)
                    b.mark:SetSize(10, 10); b.mark:SetPoint("CENTER", b.box, "CENTER")
                    b.icon = b:CreateTexture(nil, "ARTWORK")
                    b.icon:SetSize(18, 18); b.icon:SetPoint("LEFT", b.box, "RIGHT", 8, 0)
                    b.fs = Text(b, 13, TEXT)
                    b.fs:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
                    b.fs:SetWidth(half - 80); b.fs:SetWordWrap(false)
                    b:SetScript("OnClick", function(self)
                        local t = DB().seasonHidden or {}
                        DB().seasonHidden = t
                        if t[self.id] then t[self.id] = nil else t[self.id] = true end
                        self.mark:SetShown(not t[self.id])
                        if RefreshSeasonPanel then RefreshSeasonPanel() end
                    end)
                    checks[i] = b
                end
                b.id = id
                local nm, ic = ResInfo(id)
                b.fs:SetText(nm)
                if ic then b.icon:SetTexture(ic) end
                b.mark:SetShown(not hidden[id])
                local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", col * half, -(baseY + row * 30))
                b:Show()
            end
            for i = #ids + 1, #checks do checks[i]:Hide() end
        end
        controls[#controls + 1] = { refresh = Build }
    end

    ---------------------------------------------------------------- 5. 주간 정보
    do
        local pg = pages[5]
        AddHeading(pg, "FPS / 핑 툴팁에 표시할 정보")
        AddNote(pg, "툴팁은 '표시' 탭의 'FPS / 핑 표시'와 '마우스를 올리면 정보 표시'가 켜져 있어야 보입니다.", 24)
        AddToggle(pg, "tipVault", "위대한 금고 진행도", "쐐기·레이드·월드 슬롯별 달성 현황 (예: 2/3)과 다음 슬롯까지 진행도",
            function() return DB().tipVault ~= false end,
            function(v) DB().tipVault = v end)
        AddToggle(pg, "tipMplus", "이번 주 쐐기 기록", "이번 주 완료한 쐐기 횟수와 최고 단수",
            function() return DB().tipMplus ~= false end,
            function(v) DB().tipMplus = v end)
        AddToggle(pg, "tipDaily", "일일 새로고침", "주간 새로고침 아래에 일일 새로고침까지 남은 시간",
            function() return DB().tipDaily ~= false end,
            function(v) DB().tipDaily = v end)
        AddToggle(pg, "tipRaid", "레이드 귀속 진행도", "귀속 목록에 처치한 보스 수를 붙입니다 (예: 3/8 처치)",
            function() return DB().tipRaidProgress ~= false end,
            function(v) DB().tipRaidProgress = v end)
        AddToggle(pg, "vaultAlert", "로그인 시 금고 수령 알림", "받지 않은 금고 보상이 있으면 화면 중앙 문구와 채팅으로 알려줍니다",
            function() return DB().vaultAlertEnabled ~= false end,
            function(v) DB().vaultAlertEnabled = v end)
    end

    ---------------------------------------------------------------- 6. 로드아웃
    do
        local pg = pages[6]
        AddHeading(pg, "상황별 특성 로드아웃")
        AddToggle(pg, "ctxLoadout", "입장 시 특성 로드아웃 사용", "쐐기 던전 / 레이드 / PvP에 들어가면 지정한 특성 세트로 바꿀지 물어봅니다",
            function() return DB().ctxLoadoutEnabled == true end,
            function(v) DB().ctxLoadoutEnabled = v end)
        AddToggle(pg, "ctxLoadoutAuto", "묻지 않고 자동 적용", "끄면 확인 창을 띄웁니다. 전투 중이거나 특성을 바꿀 수 없을 때는 적용하지 않습니다",
            function() return DB().ctxLoadoutAuto == true end,
            function(v) DB().ctxLoadoutAuto = v end)
        AddNote(pg, "사용법: 원하는 특성 세트로 바꾼 뒤 아래 [지정]을 누르면, 지금 스펙의 그 상황용으로 저장됩니다. 스펙마다 따로 지정하세요.", 40)
        local function AddLoadoutRow(ctx)
            local row = CreateFrame("Frame", nil, pg)
            row:SetSize(CW, 42)
            row:SetPoint("TOPLEFT", 0, -pg.y)
            local l = Text(row, 14, TEXT); l:SetPoint("LEFT", 8, 0); l:SetText(SGSX.CTX_NAMES[ctx])
            local st = Text(row, 12, SUB); st:SetPoint("LEFT", 80, 0); st:SetWidth(280); st:SetWordWrap(false)
            local function MiniBtn(text, x, onClick)
                local b = CreateFrame("Button", nil, row)
                b:SetSize(64, 28); b:SetPoint("RIGHT", x, 0)
                Rect(b, "BACKGROUND", 0.16, 0.17, 0.19, 1):SetAllPoints()
                Rect(b, "HIGHLIGHT", ACCENT[1], ACCENT[2], ACCENT[3], 0.18):SetAllPoints()
                local fs = Text(b, 13, TEXT); fs:SetPoint("CENTER", 0, 0); fs:SetJustifyH("CENTER"); fs:SetText(text)
                b:SetScript("OnClick", onClick)
            end
            local function Update()
                local specID = SGSX.CurrentLoadout()
                local e = specID and SGSX.GetAssigned(specID, ctx)
                st:SetText(e and ("|cffffd100" .. (e.name or "?") .. "|r") or "지정 안 됨")
            end
            MiniBtn("해제", -8, function() SGSX.ClearLoadout(ctx); Update() end)
            MiniBtn("지정", -80, function() SGSX.AssignLoadout(ctx); Update() end)
            controls[#controls + 1] = { refresh = Update }
            pg.y = pg.y + 44
        end
        for _, ctx in ipairs(SGSX.CTX_ORDER) do AddLoadoutRow(ctx) end
    end

    ---------------------------------------------------------------- 7. 캐릭터·검색
    do
        local pg = pages[7]
        AddHeading(pg, "계정 도구")
        AddButton(pg, "openChars", "계정 현황판 열기", 180, function() win:Hide(); SGSX.ShowChars() end)
        AddNote(pg, "전 캐릭터의 골드·아이템 레벨·쐐기 점수를 표로 보여줍니다. 캐릭터마다 한 번씩 접속해야 목록에 올라갑니다.", 36)
        AddButton(pg, "openKeys", "쐐기 기록 열기", 180, function() win:Hide(); SGSX.ShowKeys() end)
        AddNote(pg, "던전별 최고 단수와 점수를 보여주고, 점수를 올릴 여지가 큰 던전 3곳을 추천합니다.", 36)
        AddButton(pg, "openFind", "아이템 검색 열기", 180, function() win:Hide(); SGSX.ShowFind() end)
        AddNote(pg, "가방은 자동으로, 은행과 전투부대 은행은 각각 한 번 열어야 기록됩니다. 채팅창에서는 /hb find 이름 으로도 열 수 있습니다.", 36)
    end

    ---------------------------------------------------------------- 8. 파티 알림
    do
        local pg = pages[8]
        AddHeading(pg, "파티 알림")
        AddToggle(pg, "paSound", "소리 알림", "아래 알림과 블러드 알림에 소리를 냅니다",
            function() return DB().paSound ~= false end, function(v) DB().paSound = v end)
        AddToggle(pg, "paFlash", "작업표시줄 깜빡임", "다른 창을 보고 있어도 와우 아이콘이 깜빡입니다",
            function() return DB().paFlash ~= false end, function(v) DB().paFlash = v end)
        AddToggle(pg, "paJoin", "파티원 가입 알림", "내 파티에 누가 들어오면 알려줍니다",
            function() return DB().paJoin ~= false end, function(v) DB().paJoin = v end)
        AddToggle(pg, "paFull", "풀파티 알림", "5명이 다 차면 화면 상단에 '풀파티'를 띄우고 소리를 냅니다",
            function() return DB().paFull ~= false end, function(v) DB().paFull = v end)
        do
            local row = CreateFrame("Frame", nil, pg)
            row:SetSize(CW, 42)
            row:SetPoint("TOPLEFT", 0, -pg.y)
            local l = Text(row, 14, TEXT); l:SetPoint("LEFT", 8, 0)
            l:SetText("풀파티 소리  |cff888888(클릭: 다음, 우클릭: 이전)|r")
            local b = CreateFrame("Button", nil, row)
            b:SetSize(150, 28); b:SetPoint("RIGHT", -8, 0)
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            Rect(b, "BACKGROUND", 0.16, 0.17, 0.19, 1):SetAllPoints()
            Rect(b, "HIGHLIGHT", ACCENT[1], ACCENT[2], ACCENT[3], 0.18):SetAllPoints()
            local fs = Text(b, 13, TEXT); fs:SetPoint("CENTER", 0, 0); fs:SetJustifyH("CENTER")
            local function Update()
                local e = SGSX.FULL_SOUNDS[DB().paFullSound or 1] or SGSX.FULL_SOUNDS[1]
                fs:SetText(e[1])
            end
            b:SetScript("OnClick", function(_, btn)
                local n = #SGSX.FULL_SOUNDS
                local i = DB().paFullSound or 1
                if btn == "RightButton" then i = i - 1 else i = i + 1 end
                if i > n then i = 1 elseif i < 1 then i = n end
                DB().paFullSound = i
                Update()
                SGSX.TestFull() -- 바꾸자마자 표시와 소리를 미리 보여줌
            end)
            controls[#controls + 1] = { refresh = Update }
            pg.y = pg.y + 46
        end
        do
            local row = CreateFrame("Frame", nil, pg)
            row:SetSize(CW, 42)
            row:SetPoint("TOPLEFT", 0, -pg.y)
            local l = Text(row, 14, TEXT); l:SetPoint("LEFT", 8, 0)
            l:SetText("풀파티 문구  |cff888888(Enter: 미리보기)|r")
            local eb = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
            eb:SetSize(190, 26); eb:SetPoint("RIGHT", -16, 0)
            eb:SetAutoFocus(false); eb:SetMaxLetters(30)
            eb:SetFont((GameFontNormal:GetFont()), 13, "")
            local loading = false
            eb:SetScript("OnTextChanged", function(self, user)
                if loading or not user then return end
                DB().paFullText = self:GetText()
            end)
            eb:SetScript("OnEnterPressed", function(self) self:ClearFocus(); SGSX.TestFull() end)
            eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
            controls[#controls + 1] = { refresh = function()
                loading = true
                eb:SetText(DB().paFullText or "풀파티")
                loading = false
            end }
            pg.y = pg.y + 46
        end
        AddToggle(pg, "paApplicant", "새 신청자 알림", "내가 만든 파티에 새 신청이 오면 알려줍니다",
            function() return DB().paApplicant ~= false end, function(v) DB().paApplicant = v end)
        AddHeading(pg, "쐐기 순간이동 팝업")
        AddToggle(pg, "tpEnabled", "파티 가입 시 순간이동 팝업", "신청한 파티에 들어가면 그 던전의 순간이동 버튼을 띄웁니다",
            function() return DB().tpEnabled ~= false end, function(v) DB().tpEnabled = v end)
    end

    ---------------------------------------------------------------- 9. 검사·블러드
    do
        local pg = pages[9]
        AddHeading(pg, "파티 구성 요약")
        AddToggle(pg, "insSummary", "파티 구성 요약", "파티원이 모이면 전문화·템렙을 한 번에 정리해 나에게만 보이게 채팅창에 표시합니다 (5인 파티만)",
            function() return DB().insSummary ~= false end, function(v) DB().insSummary = v end)
        AddHeading(pg, "블러드")
        AddToggle(pg, "lustReady", "블러드 재사용 가능 알림", "포만 디버프가 사라지면 문구와 소리로 알려줍니다",
            function() return DB().lustReady ~= false end, function(v) DB().lustReady = v; SGSX.ApplyLustState() end)
        AddToggle(pg, "lustBar", "블러드 지속시간 바", "블러드가 시작되면 남은 시간을 바로 보여줍니다 (Shift+드래그로 이동)",
            function() return DB().lustBar ~= false end, function(v) DB().lustBar = v; SGSX.ApplyLustState() end)
        AddToggle(pg, "lustClassOnly", "블러드 가능 직업만 알림", "주술사·마법사·사냥꾼·기원사일 때만 재사용 알림을 받습니다",
            function() return DB().lustClassOnly ~= false end, function(v) DB().lustClassOnly = v end)
        AddButton(pg, "lustPreview", "블러드 바 미리보기", 180, function() SGSX.Slash("lust", "") end)
    end

    ---------------------------------------------------------------- 10. 기능 안내
    do
        local pg = pages[10]
        local sf = CreateFrame("ScrollFrame", nil, pg)
        sf:SetPoint("TOPLEFT", 0, 0)
        sf:SetSize(CW, 440)
        local child = CreateFrame("Frame", nil, sf)
        child:SetSize(CW - 10, 10)
        sf:SetScrollChild(child)
        sf:EnableMouseWheel(true)
        sf:SetScript("OnMouseWheel", function(self, delta)
            local maxS = math.max(0, child:GetHeight() - self:GetHeight())
            self:SetVerticalScroll(math.min(maxS, math.max(0, self:GetVerticalScroll() - delta * 44)))
        end)
        local y = 0
        local function Guide(title, body)
            local t = Text(child, 14, ACCENT)
            t:SetPoint("TOPLEFT", 4, -y)
            t:SetText(title)
            y = y + 22
            local b = Text(child, 12, TEXT)
            b:SetPoint("TOPLEFT", 4, -y)
            b:SetWidth(CW - 28)
            b:SetSpacing(2)
            b:SetText(body)
            local h = b:GetStringHeight()
            if not h or h < 14 then
                local _, nl = body:gsub("\n", "\n")
                h = 15 * (nl + 1 + math.floor(#body / 130))
            end
            y = y + h + 16
        end
        Guide("스펙 전환 자동 적용", "스펙을 바꾸면 등록해 둔 장비 세트와 특성 세트를 자동으로 적용합니다.\n등록: 원하는 스펙·장비·특성으로 맞춘 뒤 미니맵 버튼 우클릭 (또는 /hb set 장비세트이름).\n스펙을 바꾼 뒤 적용까지 기다리는 시간은 '일반' 탭에서 조절합니다.")
        Guide("전환 문구", "적용되면 화면 중앙에 스펙·장비·특성·영웅특성을 띄웁니다. 표시 여부와 유지 시간은 '일반' 탭, 미리보기는 '정보' 탭에 있습니다.")
        Guide("미니맵 버튼", "좌클릭: 등록된 스펙 빠른 적용  /  Shift+좌클릭: 설정창\n우클릭: 현재 장비를 스펙 이름 세트로 저장하고 등록\nCtrl+클릭: 위치 잠금/해제  /  드래그: 위치 이동")
        Guide("역할에 맞는 스펙 제안", "던전·레이드에서 맡은 역할이 지금 스펙과 다르면, 맞는 스펙으로 바꿀지 물어봅니다. ('일반' 탭에서 끌 수 있음)")
        Guide("FPS / 핑 표시", "화면에 FPS와 핑(로컬(서버) ms)을 보여줍니다. Shift+드래그로 위치를 옮깁니다.\n마우스를 올리면 서버 시간, 주간·일일 새로고침, 위대한 금고, 이번 주 쐐기 기록, 던전 귀속 정보가 나옵니다. 보일 항목은 '주간 정보' 탭에서 고릅니다.")
        Guide("주간 · 일일 새로고침", "주간 새로고침은 매주 월요일 17:00(KST)까지 남은 시간, 일일 새로고침은 매일 같은 시각까지 남은 시간입니다. 게임이 주는 값이 아니라 애드온이 직접 계산한 값입니다.")
        Guide("위대한 금고 · 쐐기 기록 · 레이드 진행도", "금고는 쐐기/레이드/월드 슬롯별 달성 수(예: 2/3)와 다음 슬롯까지 진행도를 보여줍니다.\n쐐기는 이번 주 완료 횟수와 최고 단수, 귀속 목록에는 처치한 보스 수(예: 3/8 처치)를 붙여 보여줍니다.")
        Guide("금고 수령 알림", "로그인할 때 받지 않은 금고 보상이 있으면 화면 중앙 문구와 채팅으로 알려줍니다. ('주간 정보' 탭에서 끌 수 있음)")
        Guide("길드원 접속", "접속 중인 길드원 수를 보여주고, 마우스를 올리면 접속자 목록이 나옵니다. FPS/핑 옆에 붙이거나 따로 둘 수 있습니다.")
        Guide("시즌 자원 패널", "캐릭터창 옆에 시즌 자원(문장·열쇠 등)을 보여줍니다. 각 줄에 주간 획득량 (주 n/한도)이 붙고, 주간 한도를 채우면 초록색으로 바뀝니다.\n'자원 항목' 탭에서 자원별로 숨길 수 있고, '시즌 자원' 탭에서 글자 크기와 투명도를 조절합니다.")
        Guide("상황별 특성 로드아웃", "쐐기 던전 / 레이드 / PvP에 들어가면 지정해 둔 특성 세트로 바꿀지 물어봅니다 (자동 적용도 선택 가능).\n'로드아웃' 탭에서 원하는 특성 세트로 바꾼 뒤 [지정]을 누르세요. 스펙마다 따로 저장됩니다.")
        Guide("계정 현황판", "전 캐릭터의 골드·아이템 레벨·쐐기 점수를 표로 보여줍니다. 캐릭터마다 한 번씩 접속해야 목록에 올라가며, 목록에서 Shift+우클릭하면 그 캐릭터를 뺄 수 있습니다. (/hb chars)")
        Guide("쐐기 기록", "던전별 최고 단수와 점수를 보여주고, 점수가 가장 낮은 3개 던전을 '추천'으로 표시합니다. (/hb keys)")
        Guide("전 캐릭터 아이템 검색", "가방은 자동으로, 은행과 전투부대 은행은 각각 한 번 열면 기록됩니다. 이름 일부만 입력해도 찾고, 어느 캐릭터의 가방/은행에 몇 개 있는지 보여줍니다. (/hb find 이름)")
        Guide("파티 알림", "내 파티에 누가 들어오거나 새 신청이 오면 소리를 내고 와우 아이콘을 깜빡입니다. 5명이 다 차면 화면 상단에 '풀파티'를 잠깐 띄우고, 문구와 소리는 설정창에서 직접 정할 수 있습니다. (/hb full 로 미리보기, /hb tp 로 순간이동 팝업 미리보기)")
        Guide("쐐기 순간이동 팝업", "파티찾기로 신청한 파티에 들어가면 던전 아이콘과 목적지 이름만 간단히 띄웁니다. 아이콘을 누르면 순간이동합니다. 순간이동 주문이 해금돼 있어야 버튼이 나오고, 전투 중에는 전투가 끝난 뒤에 활성화됩니다. Shift+드래그로 위치를 옮깁니다. (/hb tp 던전이름 으로 미리보기)")
        Guide("파티 구성 요약", "5인 파티에서 파티원이 모이면 탱·힐·딜 구성과 평균 템렙, 각자의 전문화와 템렙(내 템렙과의 차이)을 채팅창에 한 번만 정리해서 보여줍니다. 나에게만 보이고, 공격대나 지나가는 사람은 검사하지 않습니다.\n거리가 멀거나 전투 중이면 일부 파티원은 읽지 못할 수 있고, 가까이 오면 다시 읽어서 완성된 목록을 한 번 더 보여줍니다.")
        Guide("블러드 알림 · 지속시간 바", "블러드가 시작되면 남은 시간을 바로 표시하고, 포만 디버프가 사라지면 '블러드 다시 사용 가능'을 알려줍니다. 한밤은 전투 중 오라 정보를 가릴 수 있어서 이 기능은 근사값입니다. (정확한 값을 못 읽으면 시작 후 40초, 포만 후 10분 기준으로 계산) (/hb lust 로 미리보기)")
        Guide("명령어", "'정보' 탭에 전체 명령어가 있습니다. 채팅창에 /hb help 를 입력해도 볼 수 있습니다.")
        child:SetHeight(y + 10)
    end

    ---------------------------------------------------------------- 11. 정보
    do
        local pg = pages[11]
        AddHeading(pg, "한밤나는한방")
        AddNote(pg, "스펙을 바꾸면 장비 세트와 특성을 자동으로 교체하고, 전환 문구·빠른 스펙 메뉴·FPS/핑·길드원 접속·시즌 자원·금고/쐐기 정보·상황별 특성 로드아웃·계정 현황판·아이템 검색·파티 알림·순간이동 팝업·파티 구성 요약·블러드 알림을 제공합니다.", 58)
        AddNote(pg, "제작: 야드", 22)
        pg.y = pg.y + 6
        AddHeading(pg, "명령어")
        AddNote(pg, "/hb  —  등록 현황\n/hb options  (또는 /hb 설정)  —  이 설정창\n미니맵 버튼 Shift+좌클릭  —  이 설정창\n/hb gear 장비세트이름  —  장비+특성 바로 적용\n/hb toggle  —  다음 스펙으로 전환\n/hb seasonframe  —  시즌 자원을 붙일 창 지정\n/hb season  —  시즌 자원 목록 관리\n/hb find 이름  —  전 캐릭터 아이템 검색\n/hb chars  —  계정 현황판\n/hb keys  —  쐐기 기록\n/hb loadout set|clear mplus|raid|pvp  —  상황별 특성 지정/해제\n/hb tp 던전이름  —  순간이동 팝업 미리보기\n/hb lust  —  블러드 바/알림 미리보기\n/hb help  —  전체 명령어", 236)
        pg.y = pg.y + 4
        AddButton(pg, "preview", "전환 문구 미리보기", 160, function()
            ShowPopup("테스트", "테스트장비", "테스트특성", "음영파", "Interface\\Icons\\Ability_Monk_ExplodingKeg", true)
        end)
    end

    ---------------------------------------------------------------- 열기/닫기
    win:SetScript("OnShow", function() Refresh() end)
    OpenSettings = function()
        win:Show()
        SelectCategory(selected)
        Refresh()
    end
    ToggleSettings = function()
        if win:IsShown() then win:Hide() else OpenSettings() end
    end
    SelectCategory(1)

    ---------------------------------------------------------------- 게임 기본 설정 목록의 안내 페이지
    local panel = CreateFrame("Frame", "HanbamOptionsPanel", UIParent)
    panel.name = "한밤나는한방"
    panel:Hide() -- 처음엔 숨겨둠 (UIParent 아래에 "보이는 상태"로 두면 컷신/영상이 끝나 UI가 다시 켜질 때마다 OnShow가 불림)
    local ph = Text(panel, 18, TEXT, true)
    ph:SetPoint("TOPLEFT", 16, -16)
    ph:SetText("한밤나는한방")
    local pd = Text(panel, 13, SUB)
    pd:SetPoint("TOPLEFT", 16, -48)
    pd:SetWidth(520)
    pd:SetText("이 항목을 선택하면 설정 창이 바로 열립니다. 창을 닫은 뒤 다시 열려면 아래 버튼을 누르거나 채팅창에 /hb options 를 입력하세요.")
    local pb = CreateFrame("Button", "HanbamOptionsOpenButton", panel)
    pb:SetSize(160, 30)
    pb:SetPoint("TOPLEFT", 16, -96)
    Rect(pb, "BACKGROUND", 0.16, 0.17, 0.19, 1):SetAllPoints()
    Rect(pb, "HIGHLIGHT", ACCENT[1], ACCENT[2], ACCENT[3], 0.18):SetAllPoints()
    local pbf = Text(pb, 13, ACCENT)
    pbf:SetPoint("CENTER", 0, 0)
    pbf:SetJustifyH("CENTER")
    pbf:SetText("설정 열기")
    pb:SetScript("OnClick", function() OpenSettings() end)
    -- 게임 설정 > 애드온 목록에서 한밤나는한방 을 고르면 버튼을 안 눌러도 설정 창이 바로 열림
    -- 단, 게임 설정창이 실제로 열려 있을 때만 (퀘스트 영상 스킵/ESC, Alt+Z 로 UI를 껐다 켤 때는 열면 안 됨)
    panel:SetScript("OnShow", function()
        local listOpen = (SettingsPanel and SettingsPanel.IsVisible and SettingsPanel:IsVisible())
            or (InterfaceOptionsFrame and InterfaceOptionsFrame.IsVisible and InterfaceOptionsFrame:IsVisible())
        if listOpen then OpenSettings() end
    end)

    if Settings and Settings.RegisterCanvasLayoutCategory then
        local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
        Settings.RegisterAddOnCategory(category)
        panel.categoryID = category:GetID()
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end

    SlashCmdList["HANBAM_OPTIONS_OPEN"] = ToggleSettings
end)
if not optionsOK then
    print("|cffff0000[한밤나는한방]|r 설정창 생성 실패: " .. tostring(optionsErr))
end

-- 저장된 설정을 로그인 후(= SavedVariables가 실제로 로드된 뒤) 다시 적용
-- (파일 실행 시점에 한 번 적용하는 코드는 아직 빈 테이블을 읽기 때문에 위치/크기/팝업 유지시간이 초기화되던 문제)
local sgsSettingsLoader = CreateFrame("Frame")
sgsSettingsLoader:RegisterEvent("ADDON_LOADED")
sgsSettingsLoader:RegisterEvent("PLAYER_LOGIN")
sgsSettingsLoader:SetScript("OnEvent", function(self, event, addonName)
    if event == "ADDON_LOADED" and addonName ~= "HanbamNaneunHanbang" then return end
    SpecGearSwapDB = SpecGearSwapDB or {}
    if ReloadSavedSettings then ReloadSavedSettings() end
    if SpecGearSwapDB.popupDuration then hold:SetDuration(SpecGearSwapDB.popupDuration) end
    if UpdateMinimapDisplay then UpdateMinimapDisplay() end
    ApplyPerfSettings()
    ApplyGuildSettings()
    ApplySeasonSettings()
end)

SLASH_HANBAM1 = "/hb"
SLASH_HANBAM2 = "/한방"
SLASH_HANBAM3 = "/sgs" -- 예전 명령어도 그대로 사용 가능
SlashCmdList["HANBAM"] = function(msg)
    local cmd, arg = msg:match("^(%S*)%s*(.-)$")
    if cmd ~= "" and SGSX.Slash(cmd, arg) then return end -- 새 기능 명령(find/chars/keys/loadout/tp/lust)
    if cmd == "" then
        if ShowStatusWindow then
            ShowStatusWindow()
        else
            local db = GetDB()
            for spec, info in pairs(db) do
                local specName = select(2, GetSpecializationInfo(spec))
                local iconTag = ResolveHeroIcon(info.heroName, info.heroIcon); iconTag = iconTag and ("|T" .. iconTag .. ":16:16:0:-1|t ") or ""
                print(("%s스펙 %d (%s) → 장비: %s / 특성: %s%s")
                    :format(iconTag, spec, specName or "?", info.gear or "없음", info.talentName or "없음",
                        info.heroName and (" (영웅특성: " .. info.heroName .. ")") or ""))
            end
        end
    elseif cmd == "set" and arg ~= "" then
        RegisterCurrent(arg)
    elseif cmd == "gear" and arg ~= "" then
        ApplyByGearName(arg)
    elseif cmd == "list" then
        local db = GetDB()
        for spec, info in pairs(db) do
            local specName = select(2, GetSpecializationInfo(spec))
            local iconTag = ResolveHeroIcon(info.heroName, info.heroIcon); iconTag = iconTag and ("|T" .. iconTag .. ":16:16:0:-1|t ") or ""
            print(("%s스펙 %d (%s) → 장비: %s / 특성: %s%s")
                :format(iconTag, spec, specName or "?", info.gear or "없음", info.talentName or "없음",
                    info.heroName and (" (영웅특성: " .. info.heroName .. ")") or ""))
        end
    elseif cmd == "toggle" then
        local num = GetNumSpecializations() or 0
        if num < 2 then return end
        local cur = GetSpecialization() or 1
        SetSpecializationCompat((cur % num) + 1)
    elseif cmd == "test" then
        ShowPopup("테스트", "테스트장비", "테스트특성", "음영파", "Interface\\Icons\\Ability_Monk_ExplodingKeg", true)
    elseif cmd == "seasonframe" then
        -- 시즌 자원 패널을 붙일 창을 지정. 인자 없이 쓰면 마우스를 올려둔 창(예: 커스텀 캐릭터창)을 기준으로 삼음
        local a = (arg or ""):lower()
        if a == "reset" then
            SpecGearSwapDB.seasonAnchor = nil
            print("|cff00ff00[한밤나는한방]|r 기본값으로 되돌렸습니다. (기본 캐릭터창이 있으면 그 옆에 붙음)")
        elseif a == "free" then
            SpecGearSwapDB.seasonAnchor = false
            print("|cff00ff00[한밤나는한방]|r 어느 창에도 안 붙이고 화면에 고정해 둡니다. (Shift+드래그로 이동)")
        elseif a == "character" then
            SpecGearSwapDB.seasonAnchor = "CharacterFrame"
            print("|cff00ff00[한밤나는한방]|r 기본 캐릭터창(CharacterFrame) 옆에 붙였습니다.")
        else
            local focus
            if GetMouseFoci then
                local t = GetMouseFoci()
                focus = t and t[1]
            elseif GetMouseFocus then
                focus = GetMouseFocus()
            end
            local top = focus
            while top and top.GetParent and top:GetParent() and top:GetParent() ~= UIParent do
                top = top:GetParent()
            end
            local name = top and top.GetName and top:GetName()
            if not name or top == WorldFrame or top == UIParent then
                print("|cffff0000[한밤나는한방]|r 붙일 창을 못 찾았습니다. 캐릭터창 위에 마우스를 올린 채로 /hb seasonframe 을 입력하세요. (기본 캐릭터창이면 /hb seasonframe character)")
                return
            end
            SpecGearSwapDB.seasonAnchor = name
            print(("|cff00ff00[한밤나는한방]|r '%s' 창 옆에 붙였습니다. (기본값으로: /hb seasonframe reset)"):format(name))
        end
        if SpecGearSwapDB.seasonEnabled ~= true then
            print("|cffffff00[한밤나는한방]|r 설정창(/hb options)에서 '시즌 자원 표시'를 켜야 보입니다.")
        end
        ApplySeasonSettings()
    elseif cmd == "season" then
        -- /hb season            : 목록 다시 읽기
        -- /hb season list       : 지금 보이는 자원과 추가 키워드 확인
        -- /hb season add 이름   : 이름에 그 글자가 들어간 통화를 아래 2열에 추가
        -- /hb season remove 이름 / reset : 추가 키워드 삭제 / 기본값으로
        local sub, rest = (arg or ""):match("^(%S*)%s*(.-)$")
        sub = sub:lower()
        if sub == "list" then
            local function names(ids)
                local t = {}
                for _, id in ipairs(ids or {}) do
                    if id < 0 then
                        t[#t + 1] = GetItemInfo(-id) or "금고 열쇠 파편"
                    else
                        local info = C_CurrencyInfo.GetCurrencyInfo(id)
                        t[#t + 1] = info and info.name or tostring(id)
                    end
                end
                return #t > 0 and table.concat(t, ", ") or "(없음)"
            end
            print("|cff00ff00[한밤나는한방]|r 위쪽 목록: " .. names(seasonTop))
            print("|cff00ff00[한밤나는한방]|r 아래 2열: " .. names(seasonGrid))
            print("|cff00ff00[한밤나는한방]|r 추가 키워드: " .. table.concat(GetSeasonExtraList(), ", "))
            return
        elseif sub == "add" or sub == "remove" then
            if rest == "" then
                print("|cffff0000[한밤나는한방]|r 이름을 같이 입력하세요. 예: /hb season " .. sub .. " 공허불빛")
                return
            end
            local list = {}
            for _, v in ipairs(GetSeasonExtraList()) do list[#list + 1] = v end
            if sub == "add" then
                list[#list + 1] = rest
            else
                for i = #list, 1, -1 do
                    if list[i] == rest then table.remove(list, i) end
                end
            end
            SpecGearSwapDB.seasonExtra = list
            print(("|cff00ff00[한밤나는한방]|r 추가 키워드를 %s했습니다: %s"):format(sub == "add" and "추가" or "삭제", rest))
        elseif sub == "reset" then
            SpecGearSwapDB.seasonExtra = nil
            print("|cff00ff00[한밤나는한방]|r 추가 키워드를 기본값으로 되돌렸습니다.")
        end
        seasonTop, seasonGrid = nil, nil
        ApplySeasonSettings()
        if SpecGearSwapDB.seasonEnabled ~= true then
            print("|cffffff00[한밤나는한방]|r 설정창(/hb options)에서 '시즌 자원 표시'를 켜야 보입니다.")
        end
    elseif cmd == "icondebug" then
        local specIndex = GetSpecialization()
        print(("|cffffff00[한밤나는한방 진단]|r specIndex=%s"):format(tostring(specIndex)))
        if specIndex then
            local id, sName, desc, specIcon, role = GetSpecializationInfo(specIndex)
            print(("id=%s name=%s icon=%s role=%s"):format(tostring(id), tostring(sName), tostring(specIcon), tostring(role)))
        end
        if C_ClassTalents and C_ClassTalents.GetActiveHeroTalentSpec then
            local ok, subTreeID = pcall(C_ClassTalents.GetActiveHeroTalentSpec)
            print(("hero ok=%s subTreeID=%s"):format(tostring(ok), tostring(subTreeID)))
            if ok and subTreeID and subTreeID ~= 0 then
                local okConfig, configID = pcall(C_ClassTalents.GetActiveConfigID)
                if okConfig and configID and C_Traits and C_Traits.GetSubTreeInfo then
                    local okInfo, info = pcall(C_Traits.GetSubTreeInfo, configID, subTreeID)
                    if okInfo and info then
                        print(("subTreeInfo.name=%s icon=%s"):format(tostring(info.name), tostring(info.icon)))
                    end
                end
            end
        else
            print("C_ClassTalents.GetActiveHeroTalentSpec 없음 (이 서버 미지원)")
        end
        print(("C_Traits 존재=%s"):format(tostring(C_Traits ~= nil)))
        local okPortrait = pcall(SetPortraitTexture, SGSX.btnIcon, "player")
        print(("SetPortraitTexture 성공=%s"):format(tostring(okPortrait)))
        if UpdateMinimapDisplay then
            UpdateMinimapDisplay()
            print("|cff00ff00[한밤나는한방]|r 버튼 아이콘 강제 갱신 실행함")
        else
            print("|cffff0000[한밤나는한방]|r UpdateMinimapDisplay 함수가 없음 (미니맵 버튼 생성 자체가 실패했을 가능성)")
        end
    elseif cmd == "options" or cmd == "config" or cmd == "설정" then
        if SlashCmdList["HANBAM_OPTIONS_OPEN"] then
            SlashCmdList["HANBAM_OPTIONS_OPEN"]()
        else
            print("|cffff0000[한밤나는한방]|r 설정창을 열 수 없습니다.")
        end
    elseif cmd == "help" then
        print("|cffffff00[한밤나는한방 사용법]|r")
        print("/hb  -- 등록 현황 창 보기")
        print("/hb set 장비세트이름  -- 현재 스펙에 장비+특성 등록")
        print("/hb gear 장비세트이름  -- 장비 교체 + 등록된 특성까지 같이 적용")
        print("/hb list  -- 등록된 목록 확인 (채팅)")
        print("/hb toggle  -- 다음 스펙으로 전환")
        print("/hb test  -- 팝업 미리보기")
        print("/hb options (또는 /hb 설정)  -- 설정창 열기")
        print("미니맵 버튼 Shift+좌클릭  -- 설정창 열기/닫기")
        print("/hb seasonframe  -- 마우스를 올린 창 옆에 시즌 자원 붙이기 (character / free / reset)")
        print("/hb season [list|add 이름|remove 이름|reset]  -- 시즌 자원 목록 다시 읽기/관리")
        print("/hb find 이름  -- 전 캐릭터 아이템 검색 / /hb chars  -- 계정 현황판 / /hb keys  -- 쐐기 기록")
        print("/hb loadout set|clear mplus|raid|pvp  -- 현재 특성 세트를 쐐기/레이드/PvP 입장용으로 지정/해제")
        print("/hb tp 던전이름  -- 순간이동 팝업 미리보기 / /hb lust  -- 블러드 바·알림 미리보기")
        print("|cffFF8000<파이어스톰 서버  by야드>|r")
    else
        print("|cffffff00[한밤나는한방 사용법]|r")
        print("/hb  -- 등록 현황 창 보기")
        print("/hb set 장비세트이름  -- 현재 스펙에 장비+특성 등록")
        print("/hb gear 장비세트이름  -- 장비 교체 + 등록된 특성까지 같이 적용")
        print("/hb list  -- 등록된 목록 확인 (채팅)")
        print("/hb toggle  -- 다음 스펙으로 전환")
        print("/hb test  -- 팝업 미리보기")
        print("/hb options (또는 /hb 설정)  -- 설정창 열기")
        print("미니맵 버튼 Shift+좌클릭  -- 설정창 열기/닫기")
        print("/hb seasonframe  -- 마우스를 올린 창 옆에 시즌 자원 붙이기 (character / free / reset)")
        print("/hb season [list|add 이름|remove 이름|reset]  -- 시즌 자원 목록 다시 읽기/관리")
        print("/hb find 이름  -- 전 캐릭터 아이템 검색 / /hb chars  -- 계정 현황판 / /hb keys  -- 쐐기 기록")
        print("/hb loadout set|clear mplus|raid|pvp  -- 현재 특성 세트를 쐐기/레이드/PvP 입장용으로 지정/해제")
        print("/hb tp 던전이름  -- 순간이동 팝업 미리보기 / /hb lust  -- 블러드 바·알림 미리보기")
        print("|cffFF8000<파이어스톰 서버  by야드>|r")
    end
end

-- ===== 던전/레이드 입장 시 역할에 맞는 스펙 전환 제안 =====
local roleNameKR = { TANK = "탱커", HEALER = "힐러", DAMAGER = "딜러" }

StaticPopupDialogs["SGS_SWITCH_SPEC"] = {
    text = "이 파티는 %s 역할입니다.\n%s 스펙으로 전환할까요?",
    button1 = "전환",
    button2 = "취소",
    OnAccept = function(self, data)
        if not data or not data.specIndex then return end
        SetSpecializationCompat(data.specIndex)
        TriggerApplyForSpec("역할팝업", data.specIndex)
    end,
    timeout = 20,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

-- 같은 역할의 스펙이 둘 이상일 때(예: 드루이드 딜러 = 조화/야성) 직접 고르는 선택창.
-- StaticPopup은 버튼 이름을 동적으로 못 바꾸고(한밤에서 내부 구조도 바뀜) 버튼도 최대 3개라서 직접 만듦.
local roleChoiceFrame
local function ShowRoleChoice(roleText, candidates)
    if not roleChoiceFrame then
        local fontPath = select(1, GameFontNormal:GetFont())
        local fr = CreateFrame("Frame", "HanbamRoleChoice", UIParent)
        fr:SetFrameStrata("DIALOG")
        fr:SetWidth(270)
        fr:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
        fr:EnableMouse(true)
        local bg = fr:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0, 0, 0, 0.88)
        fr.title = fr:CreateFontString(nil, "OVERLAY")
        fr.title:SetFont(fontPath, 14, "OUTLINE")
        fr.title:SetPoint("TOP", 0, -12)
        fr.title:SetWidth(250)
        fr.fontPath = fontPath
        fr.buttons = {}

        local function MakeButton(label)
            local btn = CreateFrame("Button", nil, fr)
            btn:SetSize(240, 28)
            local hl = btn:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(1, 1, 1, 0.2)
            btn.icon = btn:CreateTexture(nil, "ARTWORK")
            btn.icon:SetSize(22, 22)
            btn.icon:SetPoint("LEFT", 6, 0)
            btn.text = btn:CreateFontString(nil, "OVERLAY")
            btn.text:SetFont(fontPath, 14)
            btn.text:SetPoint("LEFT", btn.icon, "RIGHT", 8, 0)
            return btn
        end
        fr.MakeButton = MakeButton

        local cancel = MakeButton()
        cancel.icon:Hide()
        cancel.text:ClearAllPoints()
        cancel.text:SetPoint("CENTER", 0, 0)
        cancel.text:SetText("취소")
        cancel:SetScript("OnClick", function() fr:Hide() end)
        fr.cancel = cancel

        if UISpecialFrames then table.insert(UISpecialFrames, "HanbamRoleChoice") end -- ESC로 닫기
        roleChoiceFrame = fr
    end

    local fr = roleChoiceFrame
    fr.title:SetText(("이 파티는 %s 역할입니다.\n전환할 스펙을 선택하세요"):format(roleText))

    for i, c in ipairs(candidates) do
        local btn = fr.buttons[i]
        if not btn then
            btn = fr.MakeButton()
            btn:SetScript("OnClick", function(self)
                fr:Hide()
                if self.specIndex then
                    SetSpecializationCompat(self.specIndex)
                    TriggerApplyForSpec("역할선택", self.specIndex)
                end
            end)
            fr.buttons[i] = btn
        end
        btn.specIndex = c.index
        btn.text:SetText(c.name or ("스펙" .. c.index))
        if c.icon then btn.icon:SetTexture(c.icon) end
        btn:ClearAllPoints()
        btn:SetPoint("TOP", fr, "TOP", 0, -52 - (i - 1) * 32)
        btn:Show()
    end
    for i = #candidates + 1, #fr.buttons do fr.buttons[i]:Hide() end

    fr.cancel:ClearAllPoints()
    fr.cancel:SetPoint("TOP", fr, "TOP", 0, -52 - #candidates * 32 - 4)
    fr:SetHeight(52 + #candidates * 32 + 4 + 28 + 12)
    fr:Show()

    -- 안 누르고 방치하면 20초 뒤 자동으로 닫음
    fr.token = (fr.token or 0) + 1
    local myToken = fr.token
    C_Timer.After(20, function()
        if fr.token == myToken then fr:Hide() end
    end)
end

-- 같은 인스턴스+역할로는 한 번만 물어봄 (GROUP_ROSTER_UPDATE가 던전/레이드 안에서 자주 떠서
-- 그때마다 팝업이 또 뜨거나, 취소했는데 계속 다시 묻는 것 방지)
local sgsRoleAskedKey = nil

local roleCheckFrame = CreateFrame("Frame")
roleCheckFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
roleCheckFrame:RegisterEvent("PLAYER_ROLES_ASSIGNED")
roleCheckFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
roleCheckFrame:SetScript("OnEvent", function(self)
    if SpecGearSwapDB.roleSuggestEnabled == false then return end -- 꺼져 있으면 타이머조차 만들지 않음
    C_Timer.After(1.5, function()
        if SpecGearSwapDB.roleSuggestEnabled == false then return end
        if InCombatLockdown() then return end
        if StaticPopup_Visible and StaticPopup_Visible("SGS_SWITCH_SPEC") then return end
        if roleChoiceFrame and roleChoiceFrame:IsShown() then return end

        local inInstance, instanceType = IsInInstance()
        if not inInstance or (instanceType ~= "party" and instanceType ~= "raid") then
            sgsRoleAskedKey = nil -- 인스턴스를 나가면 다음 입장 때 다시 물어볼 수 있게 초기화
            return
        end
        if not IsInGroup() then return end

        local role = UnitGroupRolesAssigned("player")
        if role ~= "TANK" and role ~= "HEALER" and role ~= "DAMAGER" then return end

        local db = GetDB()
        local curSpec = GetSpecialization()

        -- 이미 현재 스펙의 역할이 파티에서 맡은 역할과 같으면 전환할 필요 없음
        if curSpec then
            local curRole = select(5, GetSpecializationInfo(curSpec))
            if curRole == role then return end
        end

        local instanceID = select(8, GetInstanceInfo())
        local askKey = tostring(instanceID) .. "-" .. role
        if sgsRoleAskedKey == askKey then return end

        -- 이 역할을 맡을 수 있고 등록까지 된 다른 스펙들을 스펙 순서대로 모음
        local candidates = {}
        local numSpecs = GetNumSpecializations() or 0
        for i = 1, numSpecs do
            local specID, specName, _, specIcon, specRole = GetSpecializationInfo(i)
            if specID and i ~= curSpec and db[i] and specRole == role then
                candidates[#candidates + 1] = { index = i, name = specName, icon = specIcon }
            end
        end

        if #candidates == 1 then
            sgsRoleAskedKey = askKey
            StaticPopup_Show("SGS_SWITCH_SPEC", roleNameKR[role] or role, candidates[1].name, { specIndex = candidates[1].index })
        elseif #candidates >= 2 then
            -- 예: 드루이드 딜러(조화/야성)처럼 후보가 여럿이면 직접 고르게 함
            sgsRoleAskedKey = askKey
            ShowRoleChoice(roleNameKR[role] or role, candidates)
        end
    end)
end)
