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
        popupHeroIcon:SetAtlas(resolvedIcon)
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
        :format(ResolveHeroIcon(heroName, heroIcon) and (SGSX.HeroTag(ResolveHeroIcon(heroName, heroIcon), 14)) or "", specName, setName,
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

-- 저장된 위치값이 '지금 그 칸에 착용 중'을 가리키는지. 판단할 수 없으면 nil
function SGSX.IsWornAt(loc, slot)
    local ok, res = pcall(function()
        if EquipmentManager_GetLocationData then
            local d = EquipmentManager_GetLocationData(loc)
            return (d.isPlayer and not d.isBags and not d.isBank and d.slot == slot) and true or false
        end
        local player, bank, bags, a, b = EquipmentManager_UnpackLocation(loc)
        local at = type(a) == "number" and a or b
        return (player and not bags and not bank and at == slot) and true or false
    end)
    if ok then return res end
end

-- 장비세트와 지금 착용이 다른 부위와 이유
function SGSX.FailedSlots(id)
    local out = {}
    local function get(fn) local ok, v = pcall(fn, id); return (ok and type(v) == "table") and v or {} end
    local items, locs, ignored = get(C_EquipmentSet.GetItemIDs), get(C_EquipmentSet.GetItemLocations), get(C_EquipmentSet.GetIgnoredSlots)
    for slot = 1, 19 do
        if not ignored[slot] then
            local want, loc, have = items[slot], locs[slot], GetInventoryItemID("player", slot)
            local why
            if type(want) == "number" and want > 1 and have ~= want then
                local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(want)) or ("아이템 " .. want)
                local count = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(want)
                why = name .. (count == 0 and " - 가방에 없음" or " - 착용 안 됨")
            elseif loc == -1 then
                why = "저장한 아이템이 사라짐(강화·변경·판매 등)"
            elseif (want == 0 or loc == 0) and have then
                why = "비워야 하는 칸에 장비가 있음"
            elseif type(loc) == "number" and loc > 1 and SGSX.IsWornAt(loc, slot) == false then
                why = "같은 이름의 다른 장비를 착용 중"
            end
            if why then out[#out + 1] = (SLOT_NAMES_KR[slot] or ("부위" .. slot)) .. "(" .. why .. ")" end
        end
    end
    -- 그래도 부위를 못 찾으면 게임이 알려주는 개수라도 표시
    if #out == 0 then
        local ok, _, _, _, _, total, worn, _, lost = pcall(C_EquipmentSet.GetEquipmentSetInfo, id)
        if ok and total then
            out[1] = ("부위 확인 불가: 세트 %d개 중 %d개 착용, 사라진 아이템 %d개"):format(total, worn or 0, lost or 0)
        end
    end
    return out
end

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
            onDone(false, SGSX.FailedSlots(id))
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

-- 애드온에서 LoadConfig를 부르면 특성 적용 시전바가 오염(taint)될 수 있어서,
-- 이미 그 특성 세트가 선택돼 있으면 아예 부르지 않음
function SGSX.LoadTalent(configID)
    local index = GetSpecialization()
    local specID = index and GetSpecializationInfo(index)
    if specID and C_ClassTalents.GetLastSelectedSavedConfigID(specID) == configID then return end
    local result = C_ClassTalents.LoadConfig(configID, true)
    if specID and result ~= Enum.LoadConfigResult.Error and C_ClassTalents.UpdateLastSelectedSavedConfigID then
        C_ClassTalents.UpdateLastSelectedSavedConfigID(specID, configID)
    end
    return result
end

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
            SGSX.LoadTalent(info.talent)
        end
        if info.pvpTalent then
            pcall(SGSX.LoadTalent, info.pvpTalent)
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

-- 영웅특성 아이콘은 파일 없이 게임에 들어있는 아틀라스를 씀
HERO_TALENT_ICON_PATHS = {
    ["죽음의 인도자"] = "talents-heroclass-deathknight-deathbringer",
    ["산레인"] = "talents-heroclass-deathknight-sanlayn",
    ["종말의 기수"] = "talents-heroclass-deathknight-rideroftheapocalypse",
    ["알드라치 파괴자"] = "talents-heroclass-demonhunter-aldrachireaver",
    ["지옥상흔"] = "talents-heroclass-demonhunter-felscarred",
    ["궤멸자"] = "talents-heroclass-demonhunter-annihilator",
    ["공허상흔"] = "talents-heroclass-demonhunter-felscarred",
    ["숲의 수호자"] = "talents-heroclass-druid-keeperofthegrove",
    ["엘룬의 대행자"] = "talents-heroclass-druid-eluneschosen",
    ["발톱의 드루이드"] = "talents-heroclass-druid-druidoftheclaw",
    ["야생추적자"] = "talents-heroclass-druid-wildstalker",
    ["불꽃형성자"] = "talents-heroclass-evoker-flameshaper",
    ["비늘사령관"] = "talents-heroclass-evoker-scalecommander",
    ["시간 감시자"] = "talents-heroclass-evoker-chronowarden",
    ["어둠순찰자"] = "talents-heroclass-hunter-darkranger",
    ["파수꾼"] = "talents-heroclass-hunter-sentinel",
    ["무리의 지도자"] = "talents-heroclass-hunter-packleader",
    ["서리불꽃"] = "talents-heroclass-mage-frostfire",
    ["주문술사"] = "talents-heroclass-mage-spellslinger",
    ["성난태양"] = "talents-heroclass-mage-sunfury",
    ["천신의 대변자"] = "talents-heroclass-monk-conduitofthecelestials",
    ["음영파"] = "talents-heroclass-monk-shadopan",
    ["조화의 종사"] = "talents-heroclass-monk-masterofharmony",
    ["태양의 사자"] = "talents-heroclass-paladin-heraldofthesun",
    ["빛의 대장장이"] = "talents-heroclass-paladin-lightsmith",
    ["기사단"] = "talents-heroclass-paladin-templar",
    ["집정관"] = "talents-heroclass-priest-archon",
    ["예언자"] = "talents-heroclass-priest-oracle",
    ["공허술사"] = "talents-heroclass-priest-voidweaver",
    ["죽음추적자"] = "talents-heroclass-rogue-deathstalker",
    ["운명결속"] = "talents-heroclass-rogue-fatebound",
    ["기만자"] = "talents-heroclass-rogue-trickster",
    ["선견자"] = "talents-heroclass-shaman-farseer",
    ["폭풍인도자"] = "talents-heroclass-shaman-stormbringer",
    ["토템술사"] = "talents-heroclass-shaman-totemic",
    ["악마학자"] = "talents-heroclass-warlock-diabolist",
    ["지옥소환사"] = "talents-heroclass-warlock-hellcaller",
    ["영혼 수확자"] = "talents-heroclass-warlock-soulharvester",
    ["거신"] = "talents-heroclass-warrior-colossus",
    ["학살자"] = "talents-heroclass-warrior-slayer",
    ["산왕"] = "talents-heroclass-warrior-mountainthane",
    ["천신합일"] = "talents-heroclass-monk-conduitofthecelestials",
    ["운명결속자"] = "talents-heroclass-rogue-fatebound",
    ["거인"] = "talents-heroclass-warrior-colossus",
}

local function IsAtlas(name)
    return type(name) == "string" and C_Texture.GetAtlasInfo(name) ~= nil
end

-- 반환값은 아틀라스 이름. 게임이 준 값을 먼저 쓰고, 없으면 영웅특성 이름으로 찾음
ResolveHeroIcon = function(heroName, rawIcon)
    if IsAtlas(rawIcon) then return rawIcon end
    heroName = CleanHeroName(heroName)
    local atlas = heroName and HERO_TALENT_ICON_PATHS[heroName]
    if IsAtlas(atlas) then return atlas end
    return nil
end

function SGSX.HeroTag(atlas, size)
    return "|A:" .. atlas .. ":" .. size .. ":" .. size .. "|a "
end

-- /hbicon : 영웅특성과 그림이 맞게 연결됐는지 눈으로 확인
SLASH_HANBAMICON1 = "/hbicon"
SlashCmdList["HANBAMICON"] = function()
    for name, atlas in pairs(HERO_TALENT_ICON_PATHS) do
        print(IsAtlas(atlas) and (SGSX.HeroTag(atlas, 24) .. name) or (name .. " - |cffff4040그림 없음|r " .. atlas))
    end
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
            heroStackIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            heroStackIcon:Show()
            heroStackBorder:Show()
            local resolvedIcon = ResolveHeroIcon(heroName, heroIcon)
            if resolvedIcon then
                heroStackIcon:SetAtlas(resolvedIcon)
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
-- 영웅특성만 바꿀 때는 스펙 변경 이벤트가 안 뜨므로, 특성 관련 이벤트도 같이 받음
-- (게임 버전에 없는 이벤트 이름이 있어도 나머지는 등록되도록 하나씩 pcall)
for _, e in ipairs({ "TRAIT_SUB_TREE_CHANGED", "TRAIT_CONFIG_UPDATED", "ACTIVE_COMBAT_CONFIG_CHANGED",
    "TRAIT_CONFIG_LIST_UPDATED", "PLAYER_TALENT_UPDATE" }) do
    pcall(iconUpdater.RegisterEvent, iconUpdater, e)
end
local iconRefreshPending = false
iconUpdater:SetScript("OnEvent", function(self, event, unit)
    if event == "PLAYER_SPECIALIZATION_CHANGED" and unit ~= "player" then return end
    UpdateButtonIcon()
    if event == "PLAYER_SPECIALIZATION_CHANGED" or event == "PLAYER_ENTERING_WORLD" then return end
    -- 특성 이벤트는 값이 반영되기 직전에 뜰 수 있어서, 잠깐 뒤에 한 번 더 읽음 (이벤트가 연달아 와도 1회만)
    if iconRefreshPending then return end
    iconRefreshPending = true
    C_Timer.After(0.5, function()
        iconRefreshPending = false
        pcall(UpdateButtonIcon)
    end)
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
SGSX.ToggleMiniLock = ToggleLock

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
            local iconTag = resolved and (SGSX.HeroTag(resolved, 18)) or ""
            GameTooltip:AddLine("현재 영웅특성: " .. iconTag .. curHeroName, 1, 0.82, 0)
        end

        if info then
            GameTooltip:AddLine("등록된 장비: " .. (info.gear or "-"), 1, 1, 1)
            GameTooltip:AddLine("등록된 특성: " .. (info.talentName or "-"), 1, 1, 1)
            if info.heroName then
                local resolved = ResolveHeroIcon(info.heroName, info.heroIcon)
                local iconTag = resolved and (SGSX.HeroTag(resolved, 18)) or ""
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
SGSX.SaveSpecSet = SaveSpecNamedSetAndRegister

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
                iconTag = iconTag .. (SGSX.HeroTag(resolved, 20))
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

-- 우클릭을 안 쓰는 칸은 우클릭을 게임 화면으로 통과시켜, 그 위에서도 우클릭 시점 회전·이동이 되게 함
function SGSX.PassRight(f, keep)
    if not (f and f.SetPassThroughButtons) then return end
    if InCombatLockdown() then
        C_Timer.After(2, function() SGSX.PassRight(f, keep) end)
        return
    end
    if keep then pcall(f.SetPassThroughButtons, f) else pcall(f.SetPassThroughButtons, f, "RightButton") end
end

-- 공통: 드래그 이동 가능한 글자 프레임 만들기 (Shift를 누른 채로만 이동 = 실수 방지)
local function CreateInfoFrame(frameName, posKey)
    local fontPath = select(1, GameFontNormal:GetFont())
    local fr = CreateFrame("Frame", frameName, UIParent)
    fr:SetFrameStrata("HIGH")
    SGSX.PassRight(fr)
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
    local txt = "FPS " .. fpsText .. "  |  핑 " .. pingText
    if perfFrame.lastTxt ~= txt then
        perfFrame.lastTxt = txt
        perfFrame.text:SetText(txt)
        FitInfoFrame(perfFrame)
    end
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

-- 길드원 접속자 목록 툴팁: 길드 이름 / 접속자수/전체 / 접속자(템렙, 레벨, 닉네임, 현재 위치)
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
                GameTooltip:AddDoubleLine(("Lv%s  %s"):format(tostring(level or "?"), colored), zone or "", 1, 1, 1, 1, 1, 1)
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
    -- 일일 새로고침: 매일 13:00 KST (= 04:00 UTC). 바꾸려면 아래 DAILY_RESET_HOUR 만 수정
    local DAILY_RESET_HOUR = 13
    function SGSX.SecondsUntilDailyReset()
        local now = (GetServerTime and GetServerTime()) or time()
        local anchor = (DAILY_RESET_HOUR - 9) * 3600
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
        local ok = pcall(SGSX.LoadTalent, entry.id)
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
            SGSX.ShowPrompt(("[%s] 입장 : 특성 세트를 '%s'(으)로 바꿀까요?"):format(ctxName, entry.name or "?"),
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
        local money = GetMoney and GetMoney() or 0
        -- 로그아웃/로딩 중에는 GetMoney()가 0으로 읽힐 수 있음 -> 기존 값 유지
        if money > 0 or c.gold == nil then c.gold = money end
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

    -- 아이템 Shift+좌클릭 -> 검색창에 아이템 이름 자동 입력 (검색창이 열려 있을 때만)
    local function FillSearchFromLink(link)
        if type(link) ~= "string" or not findWin or not findWin:IsShown() or not findBox then return end
        if not IsShiftKeyDown() then return end
        if ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() then return end -- 채팅 입력 중이면 건드리지 않음
        local name = link:match("|h%[(.-)%]|h")
        if not name and link:find("^item:") and C_Item and C_Item.GetItemNameByID then
            name = C_Item.GetItemNameByID(link)
        end
        if name and name ~= "" then findBox:SetText(name) end
    end
    if hooksecurefunc then
        if HandleModifiedItemClick then hooksecurefunc("HandleModifiedItemClick", FillSearchFromLink) end
        if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", FillSearchFromLink) end
    end

    -- ---------- 이벤트 ----------
    local ev = CreateFrame("Frame")
    -- 계정 기록(골드/가방/은행/쐐기 기록) 수집 이벤트: 설정에서 끄면 등록하지 않음 (끄면 CPU/메모리를 쓰지 않음)
    function SGSX.AcctOn() return SpecGearSwapDB.acctEnabled ~= false end
    function SGSX.ApplyAcct()
        pcall(ev.RegisterEvent, ev, "PLAYER_ENTERING_WORLD") -- 로드아웃 제안/금고 알림용으로 항상 필요
        local on = SGSX.AcctOn()
        for e in ("BAG_UPDATE_DELAYED BANKFRAME_OPENED BANKFRAME_CLOSED PLAYER_MONEY PLAYER_EQUIPMENT_CHANGED PLAYER_LOGOUT PLAYER_REGEN_ENABLED CHALLENGE_MODE_COMPLETED PLAYER_INTERACTION_MANAGER_FRAME_SHOW PLAYER_INTERACTION_MANAGER_FRAME_HIDE"):gmatch("%S+") do
            if on then pcall(ev.RegisterEvent, ev, e) else pcall(ev.UnregisterEvent, ev, e) end
        end
    end
    local sessionStarted = false
    ev:SetScript("OnEvent", function(self, event, a1, a2)
        if event == "PLAYER_ENTERING_WORLD" then
            if SGSX.AcctOn() then SGSX.QueueSnapshot(6); QueueBags() end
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

    -- 새 신청자 알림: 화면 상단 배너 + 선택한 소리
    local appBanner
    local ROLE_KR = { TANK = "탱커", HEALER = "힐러", DAMAGER = "딜러" }
    local ROLE_ORDER = { "TANK", "HEALER", "DAMAGER" }
    local function ShowApplicantBanner(n, roles)
        if not appBanner then
            local f = CreateFrame("Frame", "HanbamApplicantBanner", UIParent)
            f:SetSize(240, 44)
            f:SetPoint("TOP", UIParent, "TOP", 0, -140)
            f:SetFrameStrata("HIGH")
            f:Hide()
            local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.05, 0.055, 0.065, 0.9); bg:SetAllPoints()
            local ln = f:CreateTexture(nil, "BORDER"); ln:SetColorTexture(0.35, 0.7, 1, 0.9)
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
            appBanner = f
        end
        local parts = {}
        if roles then
            for _, r in ipairs(ROLE_ORDER) do
                local list = roles[r]
                if list and #list > 0 then
                    for _, il in ipairs(list) do
                        parts[#parts + 1] = ROLE_KR[r] .. ((il and il > 0) and (" " .. math.floor(il + 0.5)) or "")
                    end
                end
            end
        end
        local label = (#parts > 0) and (table.concat(parts, " · ") .. " 신청이 왔습니다") or "파티 신청이 왔습니다"
        appBanner.text:SetText("|cff66ccff" .. label .. "|r")
        appBanner:SetWidth(math.max(200, appBanner.text:GetStringWidth() + 64))
        appBanner.t0 = GetTime()
        appBanner:SetAlpha(1)
        appBanner:Show()
    end

    local function PlayApplicantSound()
        if not On("paSound", true) then return end
        local e = FULL_SOUNDS[On("paApplicantSound", 4)] or FULL_SOUNDS[1]
        if e and e[2] then Sound(e[2]) end
    end

    function SGSX.TestApplicant()
        ShowApplicantBanner(3, { TANK = { 625 }, HEALER = { 618 }, DAMAGER = { 630 } })
        PlayApplicantSound()
    end

    local function Ping(kind)
        if kind == "full" then
            PlayFullSound()
        elseif On("paSound", true) then
            local id
            if kind == "applicant" then id = nil -- 소리는 PlayApplicantSound 에서 따로 냄
            else id = K.IG_PLAYER_INVITE or 880 end
            if id then Sound(id) end
        end
    end

    -- 내 모집글에 새 신청자가 생겼는지 직접 확인 (이벤트 인자에 의존하지 않음)
    local seenApplicants = {}
    function SGSX.CheckApplicants()
        if not (C_LFGList and C_LFGList.GetApplicants) then return end
        local ok, apps = pcall(C_LFGList.GetApplicants)
        if not ok or type(apps) ~= "table" then return end
        local current, newCount, roles = {}, 0, {}
        for _, id in ipairs(apps) do
            current[id] = true
            if not seenApplicants[id] then
                local okI, info = pcall(C_LFGList.GetApplicantInfo, id)
                local st = okI and info and (info.applicationStatus or info.pendingApplicationStatus)
                if not info or st == nil or st == "applied" then
                    local members = (info and info.numMembers) or 1
                    newCount = newCount + members
                    for i = 1, members do
                        local okM, _, _, _, _, ilvl, _, tank, healer, dps, role =
                            pcall(C_LFGList.GetApplicantMemberInfo, id, i)
                        if okM then
                            if role ~= "TANK" and role ~= "HEALER" and role ~= "DAMAGER" then
                                role = tank and "TANK" or healer and "HEALER" or dps and "DAMAGER" or nil
                            end
                            if role then
                                roles[role] = roles[role] or {}
                                roles[role][#roles[role] + 1] = tonumber(ilvl) or 0
                            end
                        end
                    end
                end
                seenApplicants[id] = true
            end
        end
        for id in pairs(seenApplicants) do if not current[id] then seenApplicants[id] = nil end end
        if newCount > 0 and On("paApplicant", true) then
            Ping("applicant")
            PlayApplicantSound()
            ShowApplicantBanner(newCount, roles)
        end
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
        if lastCount == 0 and n >= 2 and SGSX.OnJoinedParty then
            local ok, err = pcall(SGSX.OnJoinedParty)
            if not ok then Say("|cffff5555순간이동 팝업 오류:|r " .. tostring(err)) end
        end
        lastCount = n
        if n == 0 and SGSX.HideTeleport then SGSX.HideTeleport() end
        if n == 0 then SGSX.summaryKey = nil; SGSX.summaryPartial = false end
    end

    ------------------------------------------------------------------
    -- 2) 파티 구성 요약 (파티원 전문화 / 아이템 레벨)
    --    역할은 파티 배정 정보로 즉시, 템렙·전문화는 "모집 때 알아 둔 값 → 없으면 검사" 순서로 채움
    ------------------------------------------------------------------
    local specCache = {}      -- guid -> { spec, icon, role, ilvl, class, name, t }   (검사로 읽은 값)
    local lfgMemory = {}      -- 이름 -> { ilvl, spec, icon, role, t }               (내가 모집 중일 때 신청자 정보로 미리 알아 둔 값)
    local queue, pending, pumping = {}, nil, false
    local requestedAt = {}    -- guid -> 마지막 검사 요청 시각
    local STEP = 1.0          -- 검사 요청 간격(초). 서버가 너무 잦은 요청은 무시함

    local function SafeGUID(unit)
        if not unit then return nil end
        local ok, g = pcall(UnitGUID, unit)
        if not ok or g == nil or Secret(g) then return nil end
        return g
    end

    local function SpecInfo(specID)
        if not specID or specID <= 0 then return nil end
        local fn = GetSpecializationInfoByID or GetSpecializationInfoForSpecID
        if not fn then return nil end
        local ok, _, nm, _, ic, rl = pcall(fn, specID)
        if ok then return nm, ic, rl end
        return nil
    end

    local function AssignedRole(unit)
        local ok, r = pcall(UnitGroupRolesAssigned, unit)
        if ok and (r == "TANK" or r == "HEALER" or r == "DAMAGER") then return r end
        return nil
    end

    -- 검사 결과의 종합 템렙이 0으로 오는 경우를 대비해, 착용 장비 링크로 직접 평균을 계산
    local SCAN_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17 }
    local TWO_HAND = { INVTYPE_2HWEAPON = true, INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true }
    local function ItemLevelFromLinks(unit)
        local sum, n, missing = 0, 0, 0
        for _, slot in ipairs(SCAN_SLOTS) do
            local link = GetInventoryItemLink(unit, slot)
            if link then
                local lv = GetDetailedItemLevelInfo and GetDetailedItemLevelInfo(link)
                if lv and lv > 0 then sum = sum + lv; n = n + 1 else missing = missing + 1 end
            end
        end
        if n == 0 or missing > 2 then return nil end
        local div = 16
        local main, off = GetInventoryItemLink(unit, 16), GetInventoryItemLink(unit, 17)
        if main and not off then
            local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
            local _, _, _, loc = info(main)
            if loc and TWO_HAND[loc] then div = 15 end
        end
        return sum / div
    end

    local function Process(unit, guid)
        local specID = GetInspectSpecialization and GetInspectSpecialization(unit)
        local specName, specIcon, specRole = SpecInfo(specID)
        local ilvl
        if C_PaperDollInfo and C_PaperDollInfo.GetInspectItemLevel then
            local ok, v = pcall(C_PaperDollInfo.GetInspectItemLevel, unit)
            if ok and type(v) == "number" and not Secret(v) and v > 0 then ilvl = v end
        end
        if not ilvl then
            local ok, v = pcall(ItemLevelFromLinks, unit)
            if ok then ilvl = v end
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
            if pending and GetTime() - pending.t > 5 then pending = nil end
            if not pending then
                local item = table.remove(queue, 1)
                if item then
                    local unit, guid = item.unit, item.guid
                    if UnitExists(unit) and SafeGUID(unit) == guid and UnitIsConnected(unit) and not InCombatLockdown()
                        and not (InspectFrame and InspectFrame:IsShown())
                        and CanInspect and CanInspect(unit) then
                        pending = { unit = unit, guid = guid, t = GetTime() }
                        requestedAt[guid] = GetTime()
                        NotifyInspect(unit)
                    elseif (item.tries or 0) < 4 then
                        item.tries = (item.tries or 0) + 1
                        queue[#queue + 1] = item -- 거리/전투 때문에 못 했으면 나중에 다시
                    end
                end
            end
            if #queue > 0 or pending then
                C_Timer.After(STEP, step)
            else
                pumping = false
            end
        end
        C_Timer.After(0.1, step)
    end

    local function Enqueue(unit, guid)
        local d = specCache[guid]
        if d and d.ilvl and GetTime() - d.t < 600 then return end
        if requestedAt[guid] and GetTime() - requestedAt[guid] < 3 then return end
        for _, it in ipairs(queue) do if it.guid == guid then return end end
        queue[#queue + 1] = { unit = unit, guid = guid }
        Pump()
    end

    -- 내가 파티를 모집 중일 때: 신청자 목록에 이미 템렙과 전문화가 들어 있으므로 미리 저장해 둠 (검사 불필요, 즉시 사용)
    local function SaveLFGInfo()
        if not (C_LFGList and C_LFGList.HasActiveEntryInfo and C_LFGList.GetApplicants) then return end
        local okH, has = pcall(C_LFGList.HasActiveEntryInfo)
        if not okH or not has then return end
        local okA, apps = pcall(C_LFGList.GetApplicants)
        if not okA or type(apps) ~= "table" then return end
        local now = GetTime()
        for name, m in pairs(lfgMemory) do if now - (m.t or 0) > 1800 then lfgMemory[name] = nil end end
        for _, id in ipairs(apps) do
            local okI, info = pcall(C_LFGList.GetApplicantInfo, id)
            if okI and info and info.numMembers then
                for i = 1, info.numMembers do
                    local ok, name, _, _, _, ilvl, _, _, _, _, role, _, _, _, _, _, specID =
                        pcall(C_LFGList.GetApplicantMemberInfo, id, i)
                    if ok and name and type(ilvl) == "number" and ilvl > 0 then
                        local spec, icon, srole = SpecInfo(specID)
                        local m = { ilvl = ilvl, spec = spec, icon = icon, role = role or srole, t = now }
                        lfgMemory[name] = m
                        lfgMemory[(name:gsub("%-.*$", ""))] = m -- 같은 서버는 이름만으로도 찾을 수 있게
                    end
                end
            end
        end
    end

    -- ===== 요약 출력 =====
    local function MyEntry()
        local idx = GetSpecialization()
        local _, nm, _, ic, rl
        if idx then _, nm, _, ic, rl = GetSpecializationInfo(idx) end
        local _, eq = GetAverageItemLevel()
        local _, class = UnitClass("player")
        return { name = UnitName("player"), class = class, spec = nm, icon = ic, role = AssignedRole("player") or rl,
            ilvl = (eq and eq > 0) and eq or nil, me = true, done = true }
    end

    local function EntryFor(unit)
        local guid = SafeGUID(unit)
        local name, realm = UnitName(unit)
        local _, class = UnitClass(unit)
        local e = { name = name, class = class, role = AssignedRole(unit), unit = unit, guid = guid }
        local d = guid and specCache[guid]
        if d and d.ilvl and GetTime() - d.t < 600 then
            e.spec, e.icon, e.ilvl, e.done = d.spec, d.icon, d.ilvl, true
            e.role = e.role or d.role
            return e
        end
        local m = name and (lfgMemory[name] or (realm and realm ~= "" and lfgMemory[name .. "-" .. realm]))
        if m then
            e.spec, e.icon, e.ilvl, e.done = m.spec, m.icon, m.ilvl, true
            e.role = e.role or m.role
        end
        return e
    end

    local function PartyEntries()
        local list, complete = { MyEntry() }, true
        for i = 1, GetNumGroupMembers() - 1 do
            local e = EntryFor("party" .. i)
            if e.name then
                list[#list + 1] = e
                if not e.done then complete = false end
            end
        end
        return list, complete
    end

    local function PrintSummary(list)
        SGSX.ShowPartyCard(list)
    end

    -- 파티가 바뀔 때마다 새 요약을 시작: 0.5초마다 상태를 보고, 다 모이면 즉시 출력.
    -- 8초가 지나도 못 읽은 사람이 있으면 일단 출력("확인 중…")하고, 계속 시도해서 다 읽히면 한 번 더 출력
    local summaryTicker, rosterKey
    local function StopSummary()
        if summaryTicker then summaryTicker:Cancel(); summaryTicker = nil end
    end
    local function RosterKey()
        local parts = {}
        for i = 1, GetNumGroupMembers() - 1 do parts[#parts + 1] = SafeGUID("party" .. i) or "?" end
        table.sort(parts)
        return table.concat(parts, ",")
    end
    local function StartSummary()
        StopSummary()
        local started = GetTime()
        summaryTicker = C_Timer.NewTicker(0.5, function()
            if not IsInGroup() or IsInRaid() then StopSummary(); return end
            local list, complete = PartyEntries()
            local key = RosterKey()
            if not complete then
                for _, e in ipairs(list) do
                    if not e.done and e.unit and e.guid then Enqueue(e.unit, e.guid) end
                end
            end
            local elapsed = GetTime() - started
            if complete then
                if SGSX.summaryKey ~= key or SGSX.summaryPartial then
                    SGSX.summaryKey, SGSX.summaryPartial = key, false
                    PrintSummary(list)
                end
                StopSummary()
            elseif elapsed >= 8 and SGSX.summaryKey ~= key then
                SGSX.summaryKey, SGSX.summaryPartial = key, true
                PrintSummary(list)
            end
            if elapsed > 90 then StopSummary() end
        end)
    end

    local function OnRosterSummary()
        if not IsInGroup() then
            for k in pairs(specCache) do specCache[k] = nil end
            for k in pairs(requestedAt) do requestedAt[k] = nil end
            for i = #queue, 1, -1 do queue[i] = nil end
            rosterKey = nil
            StopSummary()
            return
        end
        if not On("insSummary", true) or IsInRaid() or GetNumGroupMembers() < 2 then StopSummary(); return end
        local key = RosterKey()
        if key ~= rosterKey then
            rosterKey = key
            StartSummary()
        end
    end

    local function OnInspectReady(guid)
        if not (pending and pending.guid == guid) then return end
        local unit = pending.unit
        pending = nil
        if SafeGUID(unit) ~= guid then return end
        local d = Process(unit, guid)
        if not d.ilvl then requestedAt[guid] = nil end -- 템렙을 못 읽었으면 바로 다시 요청할 수 있게
        if not (InspectFrame and InspectFrame:IsShown()) and ClearInspectPlayer then ClearInspectPlayer() end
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
    local function MapIconBase(name)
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

    -- 쐐기 목록에 없는 던전(예: 공허흉터 투기장): 모험 안내서에서 이름으로 찾고, 그래도 없으면 기본 던전 아이콘
    local ejIconCache = {}
    -- 직접 지정한 던전 아이콘 (던전 이름 -> 텍스처 FileDataID)
    local DUNGEON_ICON_IDS = {
        ["눈부신 골짜기"] = 7354408,
        ["죽음의 골목"] = 7266213,
        ["날로라크의 소굴"] = 7266214,
        ["공허흉터 투기장"] = 7439626,
    }
    local DUNGEON_ICONS = {}
    for nm, id in pairs(DUNGEON_ICON_IDS) do DUNGEON_ICONS[Norm(nm)] = id end
    -- 던전 입구 위치 (팝업 이름 밑에 표시)
    local DUNGEON_LOC_TEXT = {
        ["눈부신 골짜기"] = "하란다르 7시",
        ["죽음의 골목"] = "실버문 5시",
        ["윈드러너 첨탑"] = "영원노래 숲 7시",
        ["날로라크의 소굴"] = "줄아만 6시",
        ["공결탑 제나스"] = "공허폭풍 3시",
        ["공허흉터 투기장"] = "공허폭풍 12시",
        ["마법학자의 정원"] = "쿠엘다나스 섬 1시",
        ["마이사라 동굴"] = "줄아만 2시",
        ["하늘탑"] = "시간길(아라크 첨탑)",
        ["사론의 구덩이"] = "시간길(얼음왕관의 성채)",
        ["삼두정의 권좌"] = "시간길(에레다스)",
        ["알게타르 대학"] = "시간길(용의섬)",
    }
    local DUNGEON_LOCS = {}
    for nm, loc in pairs(DUNGEON_LOC_TEXT) do DUNGEON_LOCS[Norm(nm)] = loc end
    local function LocFor(name)
        local key = Norm(name)
        if key == "" then return nil end
        if DUNGEON_LOCS[key] then return DUNGEON_LOCS[key] end
        for k, loc in pairs(DUNGEON_LOCS) do
            if k:find(key, 1, true) or key:find(k, 1, true) then return loc end
        end
        return nil
    end

    local function MapIconFor(name)
        local key = Norm(name)
        if key == "" then return nil end
        if DUNGEON_ICONS[key] then return DUNGEON_ICONS[key] end
        local tex = MapIconBase(name)
        if tex then return tex end
        if ejIconCache[key] ~= nil then return ejIconCache[key] or nil end
        local found -- EJ 이미지는 정사각형이 아니라 칸에 안 맞아서 쓰지 않음
        found = found or "Interface\\Icons\\Achievement_Dungeon_ClassicDungeonMaster"
        ejIconCache[key] = found
        return found
    end

    local function Edge(f, p1, p2, w, h, a)
        local t = f:CreateTexture(nil, "BORDER"); t:SetColorTexture(1, 1, 1, a)
        t:SetPoint(p1); t:SetPoint(p2)
        if w then t:SetWidth(w) end
        if h then t:SetHeight(h) end
    end

    local TP_DEF = { head = { 0.25, 0.85, 1 }, name = { 1, 0.5, 0.1 }, loc = { 0.55, 0.8, 1 } }
    function SGSX.TpGetColor(key)
        local c = SGSX.DB()["tpCol_" .. key]
        if type(c) == "table" and c[1] and c[2] and c[3] then return c[1], c[2], c[3] end
        local d = TP_DEF[key]
        return d[1], d[2], d[3]
    end
    function SGSX.TpSetColor(key, r, g, b)
        SGSX.DB()["tpCol_" .. key] = r and { r, g, b } or nil
        if SGSX.TpRefreshLook then SGSX.TpRefreshLook(true) end
    end

    -- 순간이동 창은 보호된 버튼을 품고 있어서 전투 중에는 Hide()/Show()가 막힘.
    -- 전투 중이면 투명하게만 해두고, 전투가 끝나면 실제로 숨김/표시함
    -- (지역 변수 개수 제한 때문에 SGSX 테이블에 넣어 둠)
    SGSX.tpPendingHide = {}
    SGSX.tpShowListPending = false
    function SGSX.EnsureHideWatcher()
        if SGSX.tpHideWatcher then return end
        local w = CreateFrame("Frame")
        SGSX.tpHideWatcher = w
        w:RegisterEvent("PLAYER_REGEN_ENABLED")
        w:SetScript("OnEvent", function()
            for fr2 in pairs(SGSX.tpPendingHide) do fr2:Hide(); fr2:SetAlpha(1) end
            wipe(SGSX.tpPendingHide)
            if SGSX.tpShowListPending then
                SGSX.tpShowListPending = false
                if SGSX.ShowTeleportList then SGSX.ShowTeleportList() end
            end
        end)
    end
    function SGSX.SafeHide(fr)
        if not fr then return end
        if InCombatLockdown() then
            -- 전투 중에는 보호된 창을 Hide() 할 수 없음 (이미 숨겨진 창에 불러도 차단됨).
            -- 보이고 있으면 투명하게 만들고 전투가 끝난 뒤 숨김, 이미 숨겨져 있으면 할 일 없음
            if fr:IsShown() then
                SGSX.tpPendingHide[fr] = true
                fr:SetAlpha(0)
                SGSX.EnsureHideWatcher()
            end
            return
        end
        SGSX.tpPendingHide[fr] = nil
        fr:Hide()
    end
    function SGSX.Revive(fr) SGSX.tpPendingHide[fr] = nil; fr:SetAlpha(1) end
    -- 전투가 시작되는 순간(아직 숨길 수 있을 때) 순간이동 창을 완전히 닫음.
    -- 전투 중에 닫으면 투명해질 뿐 마우스를 계속 잡아 우클릭 시점 회전이 막혔음
    do
        local w = CreateFrame("Frame")
        w:RegisterEvent("PLAYER_REGEN_DISABLED")
        w:SetScript("OnEvent", function()
            for _, name in ipairs({ "HanbamTeleportPopup", "HanbamTeleportList" }) do
                local fr = _G[name]
                if fr and fr:IsShown() then fr:Hide() end
            end
        end)
    end

    local function BuildTeleport()
        if tp then return tp end
        local f = CreateFrame("Frame", "HanbamTeleportPopup", UIParent)
        f:SetSize(220, 100)
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true); f:SetClampedToScreen(true); f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        -- Shift+좌클릭 드래그로 이동 (아이콘 위에서 잡아도 같이 움직임)
        f:SetScript("OnDragStart", function(s) if IsShiftKeyDown() then s:StartMoving() end end)
        f:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); SavePos(s, "tpPos") end)
        f:Hide()
        f.bg = f:CreateTexture(nil, "BACKGROUND"); f.bg:SetColorTexture(0, 0, 0, 0); f.bg:SetAllPoints()

        -- 순간이동 버튼 (보안 버튼: 전투 중에는 설정/표시 변경 불가)
        local b = CreateFrame("Button", "HanbamTeleportButton", f, "SecureActionButtonTemplate")
        b:SetSize(60, 60); b:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -40)
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnDragStart", function() if IsShiftKeyDown() then f:StartMoving() end end)
        b:SetScript("OnDragStop", function() f:StopMovingOrSizing(); SavePos(f, "tpPos") end)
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
            GameTooltip:AddLine("Shift+드래그: 팝업 위치 이동", 0.5, 0.8, 1)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.btn = b

        local function MakeFS()
            local fs = f:CreateFontString(nil, "OVERLAY")
            fs:SetFont(fontPath, 20, "OUTLINE")
            fs:SetJustifyH("CENTER"); fs:SetWordWrap(false)
            return fs
        end
        f.head = MakeFS()   -- +N 신화 쐐기돌
        f.title = MakeFS()  -- 던전 이름
        f.loc = MakeFS()    -- 목적지 (순간이동 도착지)

        -- 닫기: 마우스를 올렸을 때만 보임
        local close = CreateFrame("Button", nil, f)
        close:SetSize(16, 16); close:SetPoint("TOPRIGHT", -3, -3)
        local cx = close:CreateFontString(nil, "OVERLAY"); cx:SetFont(fontPath, 12, "OUTLINE"); cx:SetPoint("CENTER"); cx:SetText("x")
        close:SetAlpha(0)
        close:SetScript("OnClick", function() SGSX.SafeHide(f) end)
        close:SetScript("OnEnter", function(s) s:SetAlpha(1) end)
        close:SetScript("OnLeave", function(s) s:SetAlpha(0) end)
        f:SetScript("OnEnter", function() close:SetAlpha(0.6) end)
        f:SetScript("OnLeave", function() close:SetAlpha(0) end)
        f:SetScript("OnShow", function() if SGSX.partyEv then pcall(SGSX.partyEv.RegisterEvent, SGSX.partyEv, "SPELL_UPDATE_COOLDOWN") end end)
        f:SetScript("OnHide", function() if SGSX.partyEv then pcall(SGSX.partyEv.UnregisterEvent, SGSX.partyEv, "SPELL_UPDATE_COOLDOWN") end end)
        tp = f
        return f
    end

    -- 배치: 맨 위 목적지(작은 글자) / 왼쪽 던전 아이콘 / 오른쪽 [+N 신화 쐐기돌] 아래 [던전 이름]
    -- 글자별 크기·색은 설정창에서 바꿈 (전투 중에는 보안 버튼 위치/크기는 건드리지 않음)
    local function LayoutTeleport()
        local f = tp
        if not f then return end
        local db = SGSX.DB()
        local sc = 1
        local function Sz(k, d) return math.max(8, math.floor((tonumber(db[k]) or d) * sc + 0.5)) end
        local headSz, nameSz, locSz = Sz("tpSizeHead", 22), Sz("tpSizeName", 28), Sz("tpSizeLoc", 15)
        local iS = math.max(16, math.floor((tonumber(db.tpSizeIcon) or 60) * sc + 0.5))
        f.head:SetFont(fontPath, headSz, "OUTLINE")
        f.title:SetFont(fontPath, nameSz, "OUTLINE")
        f.loc:SetFont(fontPath, locSz, "OUTLINE")
        f.head:SetTextColor(SGSX.TpGetColor("head"))
        f.title:SetTextColor(SGSX.TpGetColor("name"))
        f.loc:SetTextColor(SGSX.TpGetColor("loc"))
        local headTxt, titleTxt, locTxt = f.head:GetText() or "", f.title:GetText() or "", f.loc:GetText() or ""
        f.head:SetText(headTxt); f.title:SetText(titleTxt); f.loc:SetText(locTxt) -- 글꼴 바뀐 뒤 폭을 다시 재도록
        local locH = locTxt ~= "" and (locSz + 6) or 0
        local hH = headTxt ~= "" and (headSz + 6) or 0
        local tH = nameSz + 6
        local headW = headTxt ~= "" and f.head:GetStringWidth() or 0
        local titleW = f.title:GetStringWidth()
        local locW = locTxt ~= "" and f.loc:GetStringWidth() or 0
        local colW = math.max(headW, titleW, locW)
        local pad, gap = 20, 10
        local textH = hH + tH
        local blockH = math.max(iS, textH)
        local top = 8 + locH
        local textOff = math.max(0, (iS - textH) / 2)   -- 아이콘이 더 크면 글자를 세로 가운데로
        local iconOff = math.max(0, (textH - iS) / 2)
        local cx = pad + iS + gap + colW / 2            -- 글자 칸의 가운데 x
        f.head:SetShown(headTxt ~= ""); f.loc:SetShown(locTxt ~= "")
        f.head:SetWidth(headW + 4); f.title:SetWidth(titleW + 4); f.loc:SetWidth(locW + 4)
        f:SetSize(math.max(150, pad * 2 + iS + gap + colW), top + blockH + 8)
        f.loc:ClearAllPoints(); f.loc:SetPoint("TOP", f, "TOPLEFT", cx, -8)
        f.head:ClearAllPoints(); f.head:SetPoint("TOP", f, "TOPLEFT", cx, -(top + textOff))
        f.title:ClearAllPoints(); f.title:SetPoint("TOP", f, "TOPLEFT", cx, -(top + textOff + hH))
        if not InCombatLockdown() then
            f.btn:ClearAllPoints()
            f.btn:SetSize(iS, iS)
            f.btn:SetPoint("TOPLEFT", f, "TOPLEFT", pad, -(top + iconOff))
        end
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
    -- level: 쐐기돌 단수(없으면 nil), mplus: 쐐기 던전 여부
    local function ApplyTeleport(name, id, inCombat, level, mplus)
        local f = BuildTeleport()
        f.curName, f.curLevel, f.curMplus = name, level, mplus
        local head = ""
        if level then head = "+" .. level .. " 신화 쐐기돌" elseif mplus then head = "신화 쐐기돌" end
        f.head:SetText(head)
        f.title:SetText(name)
        f.loc:SetText(LocFor(name) or "")
        local icon = MapIconFor(name)
        if not icon and id and C_Spell and C_Spell.GetSpellInfo then
            local okI, si = pcall(C_Spell.GetSpellInfo, id)
            if okI and si then icon = si.iconID end
        end
        f.btn.icon:SetTexture(icon or 134400)
        f.btn.icon:SetDesaturated(not id)
        f.btn:SetAlpha(id and 1 or 0.6)
        f.btn.spellID = id
        if not inCombat then
            f.btn:SetAttribute("type1", id and "spell" or nil)
            f.btn:SetAttribute("spell1", id)
        end
        LayoutTeleport()
        SGSX.Revive(f)
        f:Show()
        UpdateTeleportCooldown()
    end

    -- 설정창에서 색/크기/잠금을 바꿀 때: ensure=true 이면 안 떠 있을 때 미리보기를 띄워 바로 보여줌
    function SGSX.TpPreview() SGSX.ShowTeleport("삼두정의 권좌", nil, 3, true) end
    function SGSX.TpRefreshLook(ensure)
        if ensure and not (tp and tp:IsShown()) then SGSX.TpPreview(); return end
        if tp then LayoutTeleport() end
    end
    function SGSX.TpResetPos()
        SGSX.DB().tpPos = nil
        if tp then RestorePos(tp, "tpPos", "TOP", "TOP", 0, -170) end
    end

    function SGSX.HideTeleport() if tp then SGSX.SafeHide(tp) end end

    function SGSX.ShowTeleport(name, tries, level, mplus)
        tries = tries or 0
        if not name or name == "" then return end
        local f = BuildTeleport()
        RestorePos(f, "tpPos", "TOP", "TOP", 0, -170)
        if SGSX.HideTeleportList then SGSX.HideTeleportList() end
        local okF, id, unloaded = pcall(FindTeleport, name)
        if not okF then id, unloaded = nil, false end
        if not id and unloaded and tries < 3 then
            -- 주문 설명이 아직 로드 중이면 잠시 뒤 다시 찾음
            C_Timer.After(1, function() SGSX.ShowTeleport(name, tries + 1, level, mplus) end)
            return
        end
        if InCombatLockdown() then
            -- 전투 중에는 띄우지 않고, 전투가 끝나면 그때 보여줌
            pendingTp = { name = name, id = id, level = level, mplus = mplus }
        else
            ApplyTeleport(name, id, false, level, mplus)
        end
        tpToken = tpToken + 1
        local my = tpToken
        C_Timer.After(900, function() if tp and my == tpToken then SGSX.SafeHide(tp) end end)
    end

    ------------------------------------------------------------------
    -- 던전을 알 수 없을 때: 이번 시즌 던전 순간이동 목록 (내 주문서에 있는 것만 클릭 가능, 나머지는 회색)
    ------------------------------------------------------------------
    local tpList, listToken, pendingList = nil, 0, false
    local LIST_COLS, LIST_MAX = 4, 10
    local FillTpList

    local function BuildTpList()
        if tpList then return tpList end
        local f = CreateFrame("Frame", "HanbamTeleportList", UIParent)
        f:SetSize(388, 118)
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true); f:SetClampedToScreen(true); f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(sf) if IsShiftKeyDown() then sf:StartMoving() end end)
        f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); SavePos(sf, "tpListPos") end)
        f:Hide()
        local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.05, 0.055, 0.065, 0.92); bg:SetAllPoints()
        Edge(f, "TOPLEFT", "TOPRIGHT", nil, 1, 0.08); Edge(f, "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1, 0.08)
        Edge(f, "TOPLEFT", "BOTTOMLEFT", 1, nil, 0.08); Edge(f, "TOPRIGHT", "BOTTOMRIGHT", 1, nil, 0.08)
        f.title = f:CreateFontString(nil, "OVERLAY")
        f.title:SetFont(fontPath, 11, ""); f.title:SetTextColor(0.65, 0.67, 0.7)
        f.title:SetPoint("TOPLEFT", 10, -8)
        local close = CreateFrame("Button", nil, f)
        close:SetSize(16, 16); close:SetPoint("TOPRIGHT", -3, -3)
        local cx = close:CreateFontString(nil, "OVERLAY"); cx:SetFont(fontPath, 12, ""); cx:SetPoint("CENTER"); cx:SetText("x")
        close:SetAlpha(0)
        close:SetScript("OnClick", function() SGSX.SafeHide(f) end)
        close:SetScript("OnEnter", function(c) c:SetAlpha(1) end)
        close:SetScript("OnLeave", function(c) c:SetAlpha(0) end)
        f:SetScript("OnEnter", function() close:SetAlpha(0.6) end)
        f:SetScript("OnLeave", function() close:SetAlpha(0) end)
        f.cells = {}
        for i = 1, LIST_MAX do
            local b = CreateFrame("Button", "HanbamTeleportListBtn" .. i, f, "SecureActionButtonTemplate")
            b:SetSize(34, 34)
            local col, row = (i - 1) % LIST_COLS, math.floor((i - 1) / LIST_COLS)
            b:SetPoint("TOPLEFT", f, "TOPLEFT", 10 + col * 94, -26 - row * 44)
            b:RegisterForClicks("AnyUp", "AnyDown")
            local ring = b:CreateTexture(nil, "BACKGROUND"); ring:SetColorTexture(1, 1, 1, 0.16)
            ring:SetPoint("TOPLEFT", -1, 1); ring:SetPoint("BOTTOMRIGHT", 1, -1)
            b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetAllPoints(); b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate"); b.cd:SetAllPoints()
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 1, 1, 0.18); hl:SetAllPoints()
            b.label = f:CreateFontString(nil, "OVERLAY")
            b.label:SetFont(fontPath, 11, "")
            b.label:SetPoint("LEFT", b, "RIGHT", 5, 0); b.label:SetWidth(50); b.label:SetJustifyH("LEFT")
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                if self.spellID then
                    pcall(GameTooltip.SetSpellByID, GameTooltip, self.spellID)
                else
                    GameTooltip:AddLine(self.dungeon or "?", 1, 1, 1)
                    local lt = self.dungeon and LocFor(self.dungeon)
                    if lt then GameTooltip:AddLine(lt, 0.55, 0.8, 1) end
                    GameTooltip:AddLine("순간이동 주문이 없습니다", 1, 0.5, 0.2)
                end
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            f.cells[i] = b
        end
        f:SetScript("OnShow", function() if SGSX.partyEv then pcall(SGSX.partyEv.RegisterEvent, SGSX.partyEv, "SPELL_UPDATE_COOLDOWN") end end)
        f:SetScript("OnHide", function() if SGSX.partyEv then pcall(SGSX.partyEv.UnregisterEvent, SGSX.partyEv, "SPELL_UPDATE_COOLDOWN") end end)
        tpList = f
        return f
    end

    function SGSX.UpdateListCooldowns()
        if not (tpList and tpList:IsShown() and C_Spell and C_Spell.GetSpellCooldown) then return end
        for _, b in ipairs(tpList.cells) do
            if b:IsShown() and b.spellID then
                local ok, info = pcall(C_Spell.GetSpellCooldown, b.spellID)
                if ok and info and not Secret(info.startTime) and not Secret(info.duration) and (info.duration or 0) > 1.6 then
                    pcall(b.cd.SetCooldown, b.cd, info.startTime, info.duration)
                else
                    pcall(b.cd.Clear, b.cd)
                end
            end
        end
    end

    FillTpList = function(inCombat, tries)
        local f = BuildTpList()
        local count, unloaded = 0, false
        if C_ChallengeMode and C_ChallengeMode.GetMapTable and C_ChallengeMode.GetMapUIInfo then
            local okM, maps = pcall(C_ChallengeMode.GetMapTable)
            if okM and type(maps) == "table" then
                for i, mapID in ipairs(maps) do
                    if i > LIST_MAX then break end
                    local okN, nm = pcall(C_ChallengeMode.GetMapUIInfo, mapID)
                    if okN and type(nm) == "string" then
                        count = i
                        local b = f.cells[i]
                        local okF, id, un = pcall(FindTeleport, nm)
                        if not okF then id, un = nil, false end
                        if un then unloaded = true end
                        local icon = MapIconFor(nm)
                        if not icon and id and C_Spell and C_Spell.GetSpellInfo then
                            local okI, si = pcall(C_Spell.GetSpellInfo, id)
                            if okI and si then icon = si.iconID end
                        end
                        b.icon:SetTexture(icon or 134400)
                        b.icon:SetDesaturated(not id)
                        b.label:SetText(nm)
                        b.label:SetTextColor(id and 1 or 0.55, id and 1 or 0.57, id and 1 or 0.6)
                        b.spellID, b.dungeon = id, nm
                        if not inCombat then
                            b:SetAttribute("type1", id and "spell" or nil)
                            b:SetAttribute("spell1", id)
                        end
                        if not inCombat then b:Show() end
                    end
                end
            end
        end
        if not inCombat then for i = count + 1, LIST_MAX do f.cells[i]:Hide() end end
        f.title:SetText(count > 0 and "파티 던전을 알 수 없어요 · 순간이동 목록" or "던전 목록을 불러오지 못했어요")
        f:SetSize(388, 30 + math.max(1, math.ceil(count / LIST_COLS)) * 44 + 4)
        pendingList = inCombat and true or false
        SGSX.UpdateListCooldowns()
        if unloaded and (tries or 0) < 3 then
            C_Timer.After(1, function() if f:IsShown() then FillTpList(InCombatLockdown(), (tries or 0) + 1) end end)
        end
    end

    function SGSX.HideTeleportList() if tpList then SGSX.SafeHide(tpList) end end
    function SGSX.HideTeleport()
        if tp then SGSX.SafeHide(tp) end
        if tpList then SGSX.SafeHide(tpList) end
    end

    function SGSX.ShowTeleportList()
        if InCombatLockdown() then
            SGSX.tpShowListPending = true
            SGSX.EnsureHideWatcher()
            return
        end
        local f = BuildTpList()
        RestorePos(f, "tpListPos", "TOP", "TOP", 0, -170)
        if tp then SGSX.SafeHide(tp) end
        FillTpList(InCombatLockdown(), 0)
        SGSX.Revive(f)
        f:Show()
        listToken = listToken + 1
        local my = listToken
        C_Timer.After(900, function() if my == listToken then SGSX.SafeHide(f) end end)
    end

    -- 파티 신청 상태 추적: 신청/초대 시점에 던전 이름을 기억해 두고, 초대 수락/파티 합류 때 팝업.
    -- 어떤 이벤트가 어떻게 왔는지는 /hb tplog 로 확인할 수 있음 (팝업이 안 뜰 때 원인 파악용)
    local appDungeon = {}
    local lastInvited          -- 가장 최근에 초대받은 파티: { name, mplus, t }
    local tpLog = {}
    local function Log(msg)
        tpLog[#tpLog + 1] = ("%.0f  %s"):format(GetTime(), msg)
        if #tpLog > 20 then table.remove(tpLog, 1) end
    end
    local function ActivityNameOf(info)
        if not info then return nil, nil end
        local actID = (info.activityIDs and info.activityIDs[1]) or info.activityID
        if not actID or not (C_LFGList and C_LFGList.GetActivityInfoTable) then return nil, nil end
        local ok, ai = pcall(C_LFGList.GetActivityInfoTable, actID)
        if not ok or not ai then return nil, nil end
        -- shortName이 난이도 단어("신화" 등)만 들어 있는 던전이 있어서(예: 공허흉터 투기장) 걸러냄
        local DIFF = { ["일반"]=1, ["영웅"]=1, ["신화"]=1, ["쐐기"]=1, ["신화+"]=1, ["도전"]=1, ["공찾"]=1,
                       ["normal"]=1, ["heroic"]=1, ["mythic"]=1, ["mythic+"]=1 }
        local function Good(x)
            if type(x) ~= "string" then return false end
            x = x:gsub("^%s+", ""):gsub("%s+$", "")
            return x ~= "" and not DIFF[x:lower()]
        end
        local full = (ai.fullName or ""):gsub("%s*%(.-%)", ""):gsub("^%s+", ""):gsub("%s+$", "")
        local nm
        if Good(ai.shortName) then nm = ai.shortName
        elseif Good(full) then nm = full
        elseif Good(ai.fullName) then nm = ai.fullName end
        if not nm then return nil, ai end
        return nm, ai
    end

    -- 모집글 제목/설명에서 쐐기 단수를 읽음 (예: "+10 메카곤", "10단 구함"). 못 읽으면 nil
    local function ParseKeyLevel(...)
        for i = 1, select("#", ...) do
            local t = select(i, ...)
            if type(t) == "string" and not Secret(t) then
                local okP, n = pcall(function()
                    local s = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                    s = s:gsub("＋", "+")
                    -- "+2" 만 써 있어도, "+10 메카곤", "10단", "M10", "10" 도 모두 읽음
                    return s:match("%+%s*(%d%d?)") or s:match("(%d%d?)%s*단") or s:match("[Mm]%s*(%d%d?)")
                        or s:match("^%s*(%d%d?)%s*$")
                end)
                n = okP and tonumber(n) or nil
                if n and n >= 2 and n <= 40 then return n end
            end
        end
    end
    -- 파티찾기 창에 실제로 보이는 "+2" 같은 글자를 읽음 (모집글 제목에 단수가 없을 때)
    function SGSX.ScanLevel(frame, depth, anyVis)
        if not frame or depth > 4 then return nil end
        local found
        pcall(function()
            for _, r in ipairs({ frame:GetRegions() }) do
                if r.GetObjectType and r:GetObjectType() == "FontString" and (anyVis or r:IsVisible()) then
                    local t = r:GetText()
                    if type(t) == "string" and not Secret(t) then
                        t = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                        local n = tonumber(t:match("^%s*%+(%d%d?)%f[%D]") or t:match("^%s*%+(%d%d?)$"))
                        if n and n >= 2 and n <= 40 then found = n; return end
                    end
                end
            end
            for _, c in ipairs({ frame:GetChildren() }) do
                if anyVis or c:IsVisible() then
                    local n = SGSX.ScanLevel(c, depth + 1, anyVis)
                    if n then found = n; return end
                end
            end
        end)
        return found
    end
    -- 내가 모집한 파티의 단수: 창에 보이는 값 → 내 쐐기돌 단수(API) 순서
    function SGSX.HostLevelNow(actID)
        local lf = LFGListFrame
        if lf then
            local n = SGSX.ScanLevel(lf.ApplicationViewer, 0) or SGSX.ScanLevel(lf.EntryCreation, 0)
            if n then return n end
        end
        -- 눈알(대기열 상태) 툴팁에 뜨는 "+2" : 숨겨져 있어도 글자는 들어 있음
        local n2 = SGSX.ScanLevel(QueueStatusFrame, 0, true)
        if n2 then return n2 end
        if C_LFGList and C_LFGList.GetActiveEntryInfo then
            local okA, ai = pcall(C_LFGList.GetActiveEntryInfo)
            if okA and type(ai) == "table" then
                local n3 = ParseKeyLevel(ai.name, ai.comment)
                if n3 then return n3 end
            end
        end
        if actID and C_LFGList and C_LFGList.GetKeystoneForActivity then
            local ok, lv = pcall(C_LFGList.GetKeystoneForActivity, actID)
            lv = ok and tonumber(lv) or nil
            if lv and lv >= 2 and lv <= 40 then return lv end
        end
    end
    local function MakeD(info, nm, ai, host)
        local actID = info and ((info.activityIDs and info.activityIDs[1]) or info.activityID)
        local lv = ParseKeyLevel(info and info.name, info and info.comment)
        if not lv and host and ai and ai.isMythicPlusActivity then lv = SGSX.HostLevelNow(actID) end
        return { name = nm, cat = ai and ai.categoryID, t = GetTime(), actID = actID, host = host,
            level = lv,
            mplus = (ai and ai.isMythicPlusActivity) and true or nil }
    end

    local function Capture(resultID)
        local ok, info = pcall(C_LFGList.GetSearchResultInfo, resultID)
        if not (ok and info) then return nil end
        local nm, ai = ActivityNameOf(info)
        if not nm then return nil end
        return MakeD(info, nm, ai)
    end

    local shownName, shownAt
    local function ShowFor(d, why)
        if not On("tpEnabled", true) then return end
        if d.cat and d.cat ~= 2 then -- 2 = 던전 카테고리. 공격대·퀘스트·사용자 지정 모집글은 제외
            Log("던전 파티가 아니라서 건너뜀: " .. d.name .. " (" .. why .. ")")
            return
        end
        if shownName == d.name and shownAt and GetTime() - shownAt < 60 then -- 같은 파티로 두 번 띄우지 않음
            if d.level and d.level ~= SGSX.shownLevel then -- 단수를 나중에 알게 되면 그 값으로만 갱신
                SGSX.shownLevel = d.level
                SGSX.ShowTeleport(d.name, nil, d.level, d.mplus)
            end
            return
        end
        shownName, shownAt, SGSX.shownLevel = d.name, GetTime(), d.level
        Log("팝업 표시: " .. d.name .. " (" .. why .. ")")
        SGSX.ShowTeleport(d.name, nil, d.level, d.mplus)
        if d.host and d.mplus and not d.level then -- 모집글 등록 직후엔 창에 단수가 아직 안 떠 있을 수 있어 잠시 뒤 다시 읽음
            for _, delay in ipairs({ 0.6, 1.5, 3, 5, 8 }) do
                C_Timer.After(delay, function()
                    if shownName ~= d.name or SGSX.shownLevel then return end
                    local lv = SGSX.HostLevelNow(d.actID)
                    if lv then
                        SGSX.shownLevel = lv
                        SGSX.ShowTeleport(d.name, nil, lv, d.mplus)
                    end
                end)
            end
        end
    end

    local function OnAppStatus(resultID, newStatus)
        Log(("상태 %s  (검색결과 %s)"):format(tostring(newStatus), tostring(resultID)))
        if newStatus == "applied" or newStatus == "invited" then
            local d = Capture(resultID)
            if d then
                appDungeon[resultID] = d
                if newStatus == "invited" then lastInvited = d end
                Log("던전 확인: " .. d.name)
            else
                Log("던전 이름을 읽지 못함")
            end
        elseif newStatus == "inviteaccepted" then
            local d = appDungeon[resultID] or Capture(resultID) or lastInvited
            if d then
                ShowFor(d, "초대 수락")
            elseif On("tpEnabled", true) then
                Say("|cff888888파티 던전 정보를 읽지 못해 순간이동 팝업을 띄우지 못했습니다. (/hb tplog)|r")
            end
        elseif newStatus == "declined" or newStatus == "cancelled" or newStatus == "timedout" or newStatus == "failed" then
            appDungeon[resultID] = nil
        end
    end

    -- 보조 경로 1: 파티찾기에서 합류했다는 이벤트
    local function OnJoinedGroup(resultID)
        Log("합류 이벤트 (검색결과 " .. tostring(resultID) .. ")")
        local d = appDungeon[resultID] or Capture(resultID) or lastInvited
        if d then ShowFor(d, "합류 이벤트") end
    end

    -- 내가 파티를 모집한 경우(방장): 활성 모집글에 들어 있는 던전을 읽음
    -- 파티 구성 창에서 고른 던전을 기억해 둠 (모집글 등록 전/직후엔 활성 모집글 정보가 비어 있을 수 있음)
    local lastHostAct
    local function RememberHostAct()
        local ec = LFGListFrame and LFGListFrame.EntryCreation
        local id = ec and ec.selectedActivity
        if type(id) == "number" and id > 0 then lastHostAct = { id = id, t = GetTime() } end
    end
    if hooksecurefunc then
        for _, fn in ipairs({ "LFGListEntryCreation_Select", "LFGListEntryCreation_SetAutoCreateMode", "LFGListEntryCreation_ListGroupInternal", "LFGListEntryCreation_ListGroup" }) do
            if _G[fn] then pcall(hooksecurefunc, fn, function() pcall(RememberHostAct) end) end
        end
    end

    local function HostDungeon()
        if not (C_LFGList and C_LFGList.GetActivityInfoTable) then return nil end
        -- 1) 활성 모집글 (HasActiveEntryInfo 결과와 상관없이 GetActiveEntryInfo를 직접 시도)
        if C_LFGList.GetActiveEntryInfo then
            local ok, info = pcall(C_LFGList.GetActiveEntryInfo)
            if ok and type(info) == "table" then
                local nm, ai = ActivityNameOf(info)
                if nm then return MakeD(info, nm, ai, true) end
            end
        end
        -- 2) 파티 구성 창에서 현재 선택된 던전, 3) 마지막으로 선택했던 던전(5분 이내)
        local ec = LFGListFrame and LFGListFrame.EntryCreation
        if ec and ec:IsVisible() then
            RememberHostAct()
            if lastHostAct and GetTime() - lastHostAct.t < 5 then
                local nm, ai = ActivityNameOf({ activityID = lastHostAct.id })
                if nm then return MakeD({ activityID = lastHostAct.id }, nm, ai, true) end
            end
        end
        return nil
    end

    -- 파티에 새로 사람이 모였을 때: 내가 모집한 파티면 내 모집글의 던전, 아니면 초대 직후 3분 안에 받은 파티의 던전
    function SGSX.OnJoinedParty()
        if not On("tpEnabled", true) then return end
        local h = HostDungeon()
        if h then ShowFor(h, "내가 모집한 파티"); return end
        local d = lastInvited
        if d and GetTime() - d.t < 180 then ShowFor(d, "파티 합류"); return end
        Log("파티 던전을 아직 알 수 없어 팝업을 띄우지 않음")
    end

    -- 파티 안에서 모집글이 등록/변경되어 목적지 던전이 정해지면 그때 팝업을 띄움
    function SGSX.OnEntryUpdate()
        if not On("tpEnabled", true) then return end
        if not (C_LFGList and C_LFGList.GetActiveEntryInfo) then return end
        local ok, info = pcall(C_LFGList.GetActiveEntryInfo)
        if not ok or type(info) ~= "table" then
            -- 모집글이 취소/내려갔음: 같은 파티 중복 방지 기록을 지워서 다시 등록하면 또 뜨게 함
            shownName, shownAt, SGSX.shownLevel = nil, nil, nil
            return
        end
        if not IsInGroup() then return end
        local nm, ai = ActivityNameOf(info)
        if nm then ShowFor(MakeD(info, nm, ai, true), "모집글 등록") end
    end

    -- /hb lvl : 단수를 어디서 읽는지 확인용
    function SGSX.PrintLevelDebug()
        local function Show(label, v) print("   " .. label .. " = " .. (Secret(v) and "|cffff5555(비밀값)|r" or tostring(v))) end
        Say("단수 읽기 점검")
        local okA, ai = false, nil
        if C_LFGList and C_LFGList.GetActiveEntryInfo then okA, ai = pcall(C_LFGList.GetActiveEntryInfo) end
        local id
        if okA and type(ai) == "table" then
            Show("모집글 제목", ai.name); Show("모집글 설명", ai.comment)
            Show("제목에서 읽은 단수", ParseKeyLevel(ai.name, ai.comment))
            id = (ai.activityIDs and ai.activityIDs[1]) or ai.activityID
            Show("활동 ID", id)
            if id and C_LFGList.GetKeystoneForActivity then Show("내 쐐기돌 단수(API)", select(2, pcall(C_LFGList.GetKeystoneForActivity, id))) end
        else
            print("   활성 모집글 없음")
        end
        local lf = LFGListFrame
        Show("파티 창에서 읽은 값", lf and (SGSX.ScanLevel(lf.ApplicationViewer, 0) or SGSX.ScanLevel(lf.EntryCreation, 0)))
        Show("눈알에서 읽은 값", SGSX.ScanLevel(QueueStatusFrame, 0, true))
        Show("최종 결과", SGSX.HostLevelNow(id))
    end

    function SGSX.PrintTpLog()
        Say("순간이동 팝업 기록 (최근 " .. #tpLog .. "건)")
        if #tpLog == 0 then print("   |cff888888기록 없음 : 파티찾기 신청/초대 이벤트가 한 번도 오지 않았습니다|r") end
        for _, l in ipairs(tpLog) do print("   " .. l) end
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
        SGSX.PassRight(f)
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
    -- 파티 찾기 보기 (파티원일 때 기본 창에서 목록을 못 볼 때 쓰는 보기 전용 창)
    ------------------------------------------------------------------
    do -- 로컬 변수 200개 제한 때문에 블록으로 감쌈
    local browser
    local browserCat = 2
    local BROWSER_ROWS = 9
    local BROWSER_CATS = { { 2, "던전" }, { 3, "공격대" } }
    local ROLE_TAG = { TANK = "탱", HEALER = "힐", DAMAGER = "딜" }
    local ROLE_ATLAS = { TANK = "roleicon-tiny-tank", HEALER = "roleicon-tiny-healer", DAMAGER = "roleicon-tiny-dps" }

    local function HasAtlas(name)
        return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
    end

    -- 검색 결과의 파티원 한 명 정보 (클라이언트에 따라 테이블 또는 여러 값으로 옴)
    local function MemberOf(id, i)
        local r = { pcall(C_LFGList.GetSearchResultPlayerInfo, id, i) }
        if not r[1] then return nil end
        if type(r[2]) == "table" then
            local t = r[2]
            return { role = t.assignedRole, class = t.classFilename, className = t.className, spec = t.specName, leader = t.isLeader }
        elseif r[2] ~= nil then
            return { role = r[2], class = r[3], className = r[4], spec = r[5], leader = r[6] }
        end
        return nil
    end

    -- 내가 속한 파티의 파티장 이름 (내 파티 모집글 표시용)
    local function MyLeaderName()
        if not IsInGroup() then return nil end
        local n = GetNumGroupMembers()
        for i = 1, n do
            local u = (IsInRaid() and ("raid" .. i)) or (i == n and "player") or ("party" .. i)
            if UnitIsGroupLeader(u) then
                local nm = GetUnitName(u, true) or UnitName(u)
                return nm and (Ambiguate and Ambiguate(nm, "none") or nm)
            end
        end
        return nil
    end

    -- 배경 없이 직업 아이콘만 크게. 빈 자리는 비워 둠
    local function SetSlot(slot, m)
        slot.icon:SetShown(m ~= nil and m.class ~= nil)
        if not m or not m.class then return end
        local atlas = "classicon-" .. tostring(m.class):lower()
        if HasAtlas(atlas) then
            slot.icon:SetAtlas(atlas)
        else
            slot.icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
            local tc = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[m.class]
            if tc then slot.icon:SetTexCoord(unpack(tc)) end
        end
    end

    local ROLE_ORDER = { TANK = 1, HEALER = 2, DAMAGER = 3 }

    local function BrowserFill()
        if not browser or not browser:IsShown() then return end
        local total, ids = 0, {}
        if C_LFGList and C_LFGList.GetSearchResults then
            local ok, t, r = pcall(C_LFGList.GetSearchResults)
            if ok then total = t or 0; ids = r or {} end
        end
        for i = 1, BROWSER_ROWS do browser.rows[i].info = nil; browser.rows[i]:Hide() end
        local myLeader = MyLeaderName()
        local shown, mine = 0, 0
        local list = {}
        for _, id in ipairs(ids) do
            local ok, info = pcall(C_LFGList.GetSearchResultInfo, id)
            if ok and info and not info.isDelisted then
                local leader = info.leaderName and (Ambiguate and Ambiguate(info.leaderName, "none") or info.leaderName)
                local isMine = (myLeader and leader and leader == myLeader) and true or false
                list[#list + 1] = { id = id, info = info, mine = isMine }
            end
        end
        -- 내 파티를 맨 위로
        table.sort(list, function(x, y) if x.mine ~= y.mine then return x.mine end return false end)
        for _, e in ipairs(list) do
            if shown >= BROWSER_ROWS then break end
            shown = shown + 1
            if e.mine then mine = mine + 1 end
            local info, row = e.info, browser.rows[shown]
            row.info, row.members = info, {}
            local act = ActivityNameOf(info)
            row.title:SetText((e.mine and "|cff55ff55[내 파티]|r " or "") .. (info.name or ""))
            local ilvl = info.requiredItemLevel
            row.sub:SetText((act or "") .. ((info.leaderName and info.leaderName ~= "") and ("  |cff999999· " .. info.leaderName .. "|r") or "")
                .. ((ilvl and ilvl > 0) and ("  |cffcccccc· 템렙 " .. ilvl .. "+|r") or ""))
            row.mineBg:SetShown(e.mine)
            local num = info.numMembers or 0
            if num > 5 then
                for k = 1, 5 do row.slots[k]:Hide() end
                local tank, heal, dps = 0, 0, 0
                if C_LFGList.GetSearchResultMemberCounts then
                    local okC, c = pcall(C_LFGList.GetSearchResultMemberCounts, e.id)
                    if okC and type(c) == "table" then tank, heal, dps = c.TANK or 0, c.HEALER or 0, c.DAMAGER or 0 end
                end
                row.counts:SetText(string.format("%d명  탱%d 힐%d 딜%d", num, tank, heal, dps)); row.counts:Show()
                for k = 1, num do local m = MemberOf(e.id, k); if m then row.members[#row.members + 1] = m end end
            else
                row.counts:Hide()
                for k = 1, num do local m = MemberOf(e.id, k); if m then row.members[#row.members + 1] = m end end
                -- 역할 표시 대신 탱, 힐, 딜 순서로 놓음
                table.sort(row.members, function(x, y) return (ROLE_ORDER[x.role] or 4) < (ROLE_ORDER[y.role] or 4) end)
                for k = 1, 5 do
                    SetSlot(row.slots[k], row.members[k])
                    row.slots[k]:Show()
                end
            end
            row:Show()
        end
        if shown == 0 then
            browser.status:SetText("표시할 모집글이 없습니다")
        else
            browser.status:SetText(string.format("모집글 %d개%s · 보기 전용, 클릭하면 파티장에게 귓속말", total, mine > 0 and " · 초록색이 내 파티" or ""))
        end
    end

    local function BrowserSearch()
        if not browser then return end
        if not (C_LFGList and C_LFGList.Search) then
            browser.status:SetText("이 클라이언트에서는 검색을 쓸 수 없습니다")
            return
        end
        browser.status:SetText("검색 중...")
        local lang = C_LFGList.GetLanguageSearchFilter and C_LFGList.GetLanguageSearchFilter() or nil
        local done, err
        for _, args in ipairs({ { browserCat, 0, 0, lang }, { browserCat, 0, 0 }, { browserCat, "", 0, 0 }, { browserCat } }) do
            local ok, e = pcall(C_LFGList.Search, unpack(args, 1, 4))
            if ok then done = true; break else err = e end
        end
        if not done then
            browser.status:SetText("검색 실패: " .. tostring(err))
            Log("파티 찾기 보기 검색 실패: " .. tostring(err))
        end
    end

    local function BuildBrowser()
        if browser then return browser end
        local ROW_H = 42
        local f = CreateFrame("Frame", "HanbamPartyBrowser", UIParent)
        f:SetSize(600, 74 + BROWSER_ROWS * ROW_H)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:Hide()
        local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.05, 0.055, 0.065, 0.94); bg:SetAllPoints()
        local top = f:CreateTexture(nil, "BORDER"); top:SetColorTexture(0.35, 0.7, 1, 0.9)
        top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(2)

        local title = f:CreateFontString(nil, "OVERLAY")
        title:SetFont(fontPath, 15, ""); title:SetShadowOffset(1, -1); title:SetShadowColor(0, 0, 0, 1)
        title:SetPoint("TOPLEFT", 12, -10); title:SetText("파티 찾기 (보기 전용)")

        local function MakeBtn(label, w)
            local b = CreateFrame("Button", nil, f)
            b:SetSize(w, 22)
            local t = b:CreateTexture(nil, "BACKGROUND"); t:SetColorTexture(0.16, 0.17, 0.19, 1); t:SetAllPoints()
            local h = b:CreateTexture(nil, "HIGHLIGHT"); h:SetColorTexture(0.35, 0.7, 1, 0.22); h:SetAllPoints()
            b.sel = b:CreateTexture(nil, "ARTWORK"); b.sel:SetColorTexture(0.35, 0.7, 1, 0.35); b.sel:SetAllPoints(); b.sel:Hide()
            local fs = b:CreateFontString(nil, "OVERLAY"); fs:SetFont(fontPath, 12, ""); fs:SetPoint("CENTER")
            fs:SetText(label)
            return b
        end

        f.catBtns = {}
        local prev
        for _, c in ipairs(BROWSER_CATS) do
            local b = MakeBtn(c[2], 64)
            if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("TOPLEFT", 12, -34) end
            b:SetScript("OnClick", function()
                browserCat = c[1]
                for _, ob in ipairs(f.catBtns) do ob.sel:SetShown(ob.cat == browserCat) end
                BrowserSearch()
            end)
            b.cat = c[1]
            f.catBtns[#f.catBtns + 1] = b
            prev = b
        end
        local refresh = MakeBtn("새로고침", 70)
        refresh:SetPoint("LEFT", prev, "RIGHT", 12, 0)
        refresh:SetScript("OnClick", BrowserSearch)

        local close = CreateFrame("Button", nil, f)
        close:SetSize(24, 24); close:SetPoint("TOPRIGHT", -6, -6)
        local cfs = close:CreateFontString(nil, "OVERLAY"); cfs:SetFont(fontPath, 16, ""); cfs:SetPoint("CENTER"); cfs:SetText("x")
        close:SetScript("OnClick", function() f:Hide() end)

        f.status = f:CreateFontString(nil, "OVERLAY")
        f.status:SetFont(fontPath, 11, ""); f.status:SetTextColor(0.7, 0.7, 0.7)
        f.status:SetPoint("BOTTOMLEFT", 12, 8)

        f.rows = {}
        for i = 1, BROWSER_ROWS do
            local r = CreateFrame("Button", nil, f)
            r:SetSize(576, ROW_H - 3)
            r:SetPoint("TOPLEFT", 12, -64 - (i - 1) * ROW_H)
            local rb = r:CreateTexture(nil, "BACKGROUND"); rb:SetColorTexture(1, 1, 1, 0.04); rb:SetAllPoints()
            r.mineBg = r:CreateTexture(nil, "BACKGROUND", nil, 1); r.mineBg:SetColorTexture(0.2, 0.8, 0.3, 0.2); r.mineBg:SetAllPoints(); r.mineBg:Hide()
            local h = r:CreateTexture(nil, "HIGHLIGHT"); h:SetColorTexture(1, 1, 1, 0.08); h:SetAllPoints()
            r.title = r:CreateFontString(nil, "OVERLAY"); r.title:SetFont(fontPath, 13, "")
            r.title:SetTextColor(1, 0.82, 0)
            r.title:SetPoint("TOPLEFT", 8, -5); r.title:SetWidth(380); r.title:SetJustifyH("LEFT"); r.title:SetWordWrap(false)
            r.sub = r:CreateFontString(nil, "OVERLAY"); r.sub:SetFont(fontPath, 11, "")
            r.sub:SetTextColor(0.75, 0.75, 0.75)
            r.sub:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -3); r.sub:SetWidth(400); r.sub:SetJustifyH("LEFT"); r.sub:SetWordWrap(false)
            r.slots = {}
            for k = 1, 5 do
                local sl = CreateFrame("Frame", nil, r)
                sl:SetSize(32, 32)
                sl:SetPoint("RIGHT", r, "RIGHT", -8 - (5 - k) * 35, 0)
                sl.icon = sl:CreateTexture(nil, "ARTWORK"); sl.icon:SetAllPoints()
                r.slots[k] = sl
            end
            r.counts = r:CreateFontString(nil, "OVERLAY"); r.counts:SetFont(fontPath, 12, "")
            r.counts:SetPoint("RIGHT", -10, 0); r.counts:SetJustifyH("RIGHT")
            r:SetScript("OnEnter", function(self)
                local info = self.info
                if not info then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(info.name or "?", 1, 0.82, 0)
                local act = ActivityNameOf(info)
                if act then GameTooltip:AddLine(act, 1, 1, 1) end
                if info.requiredItemLevel and info.requiredItemLevel > 0 then
                    GameTooltip:AddLine("필요 아이템 레벨: " .. info.requiredItemLevel, 0.9, 0.9, 0.9)
                end
                if info.leaderName then GameTooltip:AddLine("파티장: " .. info.leaderName, 0.8, 0.8, 0.8) end
                if info.comment and info.comment ~= "" then GameTooltip:AddLine(info.comment, 1, 0.82, 0, true) end
                if self.members and #self.members > 0 then
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine("구성원:", 0.6, 0.8, 1)
                    for _, m in ipairs(self.members) do
                        local c = (m.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[m.class]) or { r = 1, g = 1, b = 1 }
                        local role = ROLE_TAG[m.role or ""] or "?"
                        GameTooltip:AddLine(string.format("[%s] %s%s", role, m.className or m.class or "?",
                            (m.spec and m.spec ~= "") and (" - " .. m.spec) or ""), c.r, c.g, c.b)
                    end
                end
                if info.age then GameTooltip:AddLine(string.format("등록 후 %d분", math.floor(info.age / 60)), 0.6, 0.6, 0.6) end
                GameTooltip:AddLine("클릭: 파티장에게 귓속말", 0.35, 0.7, 1)
                GameTooltip:Show()
            end)
            r:SetScript("OnLeave", function() GameTooltip:Hide() end)
            r:SetScript("OnClick", function(self)
                local info = self.info
                if info and info.leaderName and ChatFrame_OpenChat then
                    ChatFrame_OpenChat("/w " .. info.leaderName .. " ")
                end
            end)
            r:Hide()
            f.rows[i] = r
        end
        f:SetScript("OnShow", function(self)
            for _, ob in ipairs(self.catBtns) do ob.sel:SetShown(ob.cat == browserCat) end
            BrowserSearch()
        end)
        browser = f
        return f
    end

    function SGSX.ToggleBrowser()
        local f = BuildBrowser()
        if f:IsShown() then f:Hide() else f:Show() end
    end
    function SGSX.BrowserUpdate() pcall(BrowserFill) end

    -- 던전 및 공격대 창 오른쪽 위에 열기 버튼
    local function SetupBrowserButton()
        if SpecGearSwapDB.browserEnabled == false then
            if SGSX.browserBtn then SGSX.browserBtn:Hide() end
            return
        end
        if SGSX.browserBtn then SGSX.browserBtn:Show(); return end
        if not PVEFrame then return end
        local b = CreateFrame("Button", nil, PVEFrame)
        b:SetSize(96, 20)
        b:SetPoint("TOPRIGHT", PVEFrame, "TOPRIGHT", -34, -4)
        local t = b:CreateTexture(nil, "BACKGROUND"); t:SetColorTexture(0.05, 0.055, 0.065, 0.9); t:SetAllPoints()
        local h = b:CreateTexture(nil, "HIGHLIGHT"); h:SetColorTexture(0.35, 0.7, 1, 0.25); h:SetAllPoints()
        local fs = b:CreateFontString(nil, "OVERLAY"); fs:SetFont(fontPath, 12, ""); fs:SetPoint("CENTER")
        fs:SetText("|cff66ccff파티 목록 보기|r")
        b:SetScript("OnClick", SGSX.ToggleBrowser)
        SGSX.browserBtn = b
    end
    SGSX.ApplyBrowserButton = SetupBrowserButton
    if SpecGearSwapDB.browserEnabled ~= false then
        pcall(SetupBrowserButton)
        if not SGSX.browserBtn and C_Timer then C_Timer.After(2, function() pcall(SetupBrowserButton) end) end
    end
    end

    ------------------------------------------------------------------
    -- 이벤트 / 슬래시
    ------------------------------------------------------------------
    local ev = CreateFrame("Frame")
    local function Reg(e, want)
        if want then pcall(ev.RegisterEvent, ev, e) else pcall(ev.UnregisterEvent, ev, e) end
    end
    -- 켜진 기능에 필요한 이벤트만 등록 (꺼진 기능은 이벤트를 받지 않음)
    function SGSX.ApplyPartyEvents()
        local tp = On("tpEnabled", true)
        local browser = SpecGearSwapDB.browserEnabled ~= false
        local roster = On("paJoin", true) or On("paFull", true) or On("insSummary", true)
        local applicant = On("paApplicant", true) or tp or browser
        if roster and not ev:IsEventRegistered("GROUP_ROSTER_UPDATE") then
            lastCount = IsInGroup() and GetNumGroupMembers() or 0 -- 다시 켤 때 가짜 풀파티 알림 방지
        end
        Reg("PLAYER_ENTERING_WORLD", true)
        Reg("GROUP_ROSTER_UPDATE", roster)
        Reg("INSPECT_READY", On("insSummary", true))
        Reg("LFG_LIST_APPLICANT_LIST_UPDATED", applicant)
        Reg("LFG_LIST_APPLICANT_UPDATED", applicant)
        Reg("LFG_LIST_ACTIVE_ENTRY_UPDATE", tp or browser)
        Reg("LFG_LIST_APPLICATION_STATUS_UPDATED", tp)
        Reg("LFG_LIST_JOINED_GROUP", tp)
        Reg("LFG_LIST_SEARCH_RESULTS_RECEIVED", tp or browser)
        Reg("PLAYER_REGEN_ENABLED", tp)
        Reg("PLAYER_REGEN_DISABLED", tp)
        if SGSX.ApplyBrowserButton then SGSX.ApplyBrowserButton() end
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
        elseif event == "LFG_LIST_APPLICANT_LIST_UPDATED" or event == "LFG_LIST_APPLICANT_UPDATED" then
            pcall(SaveLFGInfo)
            pcall(SGSX.CheckApplicants)
        elseif event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" then
            if SGSX.BrowserUpdate then SGSX.BrowserUpdate() end
        elseif event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" then
            if SGSX.OnEntryUpdate then pcall(SGSX.OnEntryUpdate) end
        elseif event == "LFG_LIST_APPLICATION_STATUS_UPDATED" then
            local ok, err = pcall(OnAppStatus, a1, a2)
            if not ok then Say("|cffff5555순간이동 팝업 오류:|r " .. tostring(err)) end
        elseif event == "LFG_LIST_JOINED_GROUP" then
            local ok, err = pcall(OnJoinedGroup, a1)
            if not ok then Say("|cffff5555순간이동 팝업 오류:|r " .. tostring(err)) end
        elseif event == "INSPECT_READY" then
            pcall(OnInspectReady, a1)
        elseif event == "SPELL_UPDATE_COOLDOWN" then
            UpdateTeleportCooldown()
            SGSX.UpdateListCooldowns()
        elseif event == "PLAYER_REGEN_ENABLED" then
            if pendingList and tpList and tpList:IsShown() then FillTpList(false, 0) end
            if pendingTp then
                local p = pendingTp
                pendingTp = nil
                local inInst, typ = IsInInstance()
                if not (inInst and typ == "party") then ApplyTeleport(p.name, p.id, false, p.level, p.mplus) end
            end
        elseif event == "PLAYER_REGEN_DISABLED" then
            -- 전투 시작: 순간이동 팝업/목록 숨김 (팝업은 전투 후 다시 보여줌)
            if tp and tp:IsShown() then
                pendingTp = { name = tp.curName, id = tp.btn.spellID, level = tp.curLevel, mplus = tp.curMplus }
                SGSX.SafeHide(tp)
            end
            if tpList and tpList:IsShown() then SGSX.SafeHide(tpList) end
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
            local name, lv = nil, nil
            if arg and arg ~= "" then
                name, lv = arg:match("^(.-)%s+%+?(%d+)$")
                if not name then name = arg end
            end
            if not name and C_ChallengeMode and C_ChallengeMode.GetMapTable then
                local okM, maps = pcall(C_ChallengeMode.GetMapTable)
                if okM and maps and maps[1] then
                    local okN, nm = pcall(C_ChallengeMode.GetMapUIInfo, maps[1])
                    if okN then name = nm end
                end
            end
            if name then SGSX.ShowTeleport(name, nil, tonumber(lv), true) else Say("/hb tp 던전이름 [단수]  -- 순간이동 팝업 미리보기") end
            return true
        end
        if cmd == "tplog" then SGSX.PrintTpLog(); return true end
        if cmd == "lvl" then SGSX.PrintLevelDebug(); return true end
        if cmd == "tplist" then SGSX.ShowTeleportList(); return true end
        if cmd == "파티찾기" or cmd == "파티목록" then SGSX.ToggleBrowser(); return true end
        if cmd == "full" or cmd == "풀파티" then
            SGSX.TestFull()
            return true
        end
        if cmd == "app" or cmd == "신청" then
            SGSX.TestApplicant()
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
local SEASON_TOP_ROW_H = 26
local SEASON_GRID_ROW_H = 24
local SEASON_TOP_PATTERNS = { "용맹석", "문장", "Crest", "Valorstone" }
local SEASON_DEFAULT_EXTRA = {
    "공허불빛 이회토", "공허빛 말암돌", "둔둔의 조각", "둥둥의 파편",
    "공허핵", "혼돈의 공허핵", "비전력", "차오르는 비전력",
    "이슬 머금은 마나 결정", "고통의 잔재", "광휘의 불꽃", "고뇌의 잔여물",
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
        "차오르는 비전력", "고통의 잔재", "고뇌의 잔여물",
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

-- 전문기술 화폐 -> 전문기술 스킬라인 ID (이 캐릭터가 그 전문기술을 배웠을 때만 표시)
local PROFESSION_ACUITY_BY_ID = {
    [3256] = 171, [3259] = 202, [3264] = 186, [3257] = 164, [3258] = 333, [3260] = 182,
    [3261] = 773, [3262] = 755, [3263] = 165, [3265] = 393, [3266] = 197,
}
local PROFESSION_ACUITY_BY_NAME = {
    ["장인 연금술사의 기개"] = 171, ["장인 기계공학자의 기개"] = 202, ["장인 광부의 기개"] = 186,
    ["장인 대장기술자의 기개"] = 164, ["장인 대장장이의 기개"] = 164, ["장인 마법부여사의 기개"] = 333,
    ["장인 약초채집사의 기개"] = 182, ["장인 주문각인사의 기개"] = 773, ["장인 보석세공사의 기개"] = 755,
    ["장인 가죽세공사의 기개"] = 165, ["장인 무두장이의 기개"] = 393, ["장인 재봉술사의 기개"] = 197,
    ["장인 재봉사의 기개"] = 197,
}
-- 이 캐릭터가 배운 전문기술 스킬라인 집합. 읽을 수 없으면 nil (그때는 걸러내지 않고 모두 표시)
local function PlayerProfessionLines()
    if not GetProfessions or not GetProfessionInfo then return nil end
    local ok, set = pcall(function()
        local t = {}
        for _, idx in ipairs({ GetProfessions() }) do
            if idx then
                local line = select(7, GetProfessionInfo(idx))
                if line then t[line] = true end
            end
        end
        return t
    end)
    return ok and set or nil
end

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
    local ownedLines = PlayerProfessionLines()
    local function AddToView(viewName, id, name)
        if seen[viewName][id] then return end
        -- 전문기술 화폐는 그 전문기술을 배운 캐릭터에게만 표시
        local need = PROFESSION_ACUITY_BY_ID[id] or PROFESSION_ACUITY_BY_NAME[name or ""]
        if need and ownedLines and not ownedLines[need] then return end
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
        -- 전문기술 화폐("장인 ○○사의 기개"): 이 캐릭터의 화폐 목록에 있는 것만 자동으로 추가
        -- (재봉술, 가죽세공 등 어떤 전문기술이든 이름 규칙으로 잡음)
        if e.name and e.name:find("^장인 ") and e.name:find("의 기개", 1, true) then
            AddToView("midnight", e.id, e.name)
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

-- Shift+드래그로 어디든 이동. 원래 자리(캐릭터창 옆) 근처에 놓으면 자석처럼 다시 붙음
-- 게임의 StartMoving 은 놓은 뒤 위치를 못 돌려주는 경우가 있어, 마우스 좌표로 직접 계산함
local seasonDrag = CreateFrame("Frame")
local function SeasonDragStop(fr)
    if not fr.dragging then return end
    fr.dragging = false
    seasonDrag:SetScript("OnUpdate", nil)
    local x, y = fr.dragX, fr.dragY   -- 창 왼쪽 위 (화면 왼쪽 아래 기준, 창 배율 단위)
    local pos = { point = "TOPLEFT", relPoint = "BOTTOMLEFT", x = x, y = y }
    local anchor = fr.anchorFrame
    if not anchor then SpecGearSwapDB.seasonPos = pos; return end
    local k = anchor:GetEffectiveScale() / fr:GetEffectiveScale()
    local right, top = anchor:GetRight(), anchor:GetTop()
    if right and top and math.abs(x - (right * k + 12)) < 60 and math.abs(y - (top * k - 8)) < 60 then
        SpecGearSwapDB.seasonFree = nil   -- 붙기
        fr.docked = true
        fr:ClearAllPoints()
        fr:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 12, -8)
    else
        SpecGearSwapDB.seasonFree = pos   -- 떨어뜨려 둔 위치 (표시는 계속 캐릭터창과 같이)
    end
    if RefreshSeasonPanel then RefreshSeasonPanel() end
end
local function SeasonDragStart(fr)
    if not IsShiftKeyDown() then return end
    local scale = fr:GetEffectiveScale()
    local left, top = fr:GetLeft(), fr:GetTop()
    local anchor = fr.anchorFrame
    if not (left and top) and anchor and anchor:GetRight() then
        local k = anchor:GetEffectiveScale() / scale
        left, top = anchor:GetRight() * k + 12, anchor:GetTop() * k - 8
    end
    if not (left and top) then return end
    local cx, cy = GetCursorPosition()
    local ox, oy = left - cx / scale, top - cy / scale
    local function Move()
        local mx, my = GetCursorPosition()
        fr.dragX, fr.dragY = mx / scale + ox, my / scale + oy
        fr:ClearAllPoints()
        fr:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", fr.dragX, fr.dragY)
    end
    fr.dragging, fr.docked = true, false
    Move()
    seasonDrag:SetScript("OnUpdate", function()
        if not fr:IsShown() or not IsMouseButtonDown("LeftButton") then SeasonDragStop(fr) else Move() end
    end)
end

local function EnsureSeasonFrame()
    if seasonFrame then return end
    local fontPath = select(1, GameFontNormal:GetFont())
    local fr = CreateFrame("Frame", "HanbamSeasonFrame", UIParent)
    SGSX.PassRight(fr)
    fr:SetFrameStrata("HIGH")
    fr:SetMovable(true)
    fr:SetClampedToScreen(true)
    fr:EnableMouse(true)
    fr:RegisterForDrag("LeftButton")
    fr.fontPath = fontPath
    fr.cells = {}
    -- 뒤 배경: 게임 화면 위에서도 글씨가 또렷하게 보이도록 어두운 판을 깖
    fr.bg = CreateFrame("Frame", nil, fr, "BackdropTemplate")
    fr.bg:SetPoint("TOPLEFT", fr, "TOPLEFT", -10, 8)
    fr.bg:SetPoint("BOTTOMRIGHT", fr, "BOTTOMRIGHT", 10, -8)
    fr.bg:SetFrameLevel(math.max(fr:GetFrameLevel() - 1, 0))
    fr.bg:EnableMouse(false)
    fr.bg:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    fr.bg:SetBackdropColor(0.04, 0.04, 0.06, 0.80)
    fr.bg:SetBackdropBorderColor(1, 0.82, 0, 0.35)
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
        SGSX.PassRight(c)
        c:RegisterForDrag("LeftButton") -- 칸 위에서 잡아도 패널이 같이 움직이게(자유 위치일 때)
        c:SetScript("OnDragStart", function() SeasonDragStart(seasonFrame) end)
        c:SetScript("OnDragStop", function() SeasonDragStop(seasonFrame) end)
        c.icon = c:CreateTexture(nil, "ARTWORK")
        c.icon:SetPoint("LEFT", 0, 0)
        c.text = c:CreateFontString(nil, "OVERLAY")
        c.text:SetFont(seasonFrame.fontPath, 14, "OUTLINE")
        c.text:SetPoint("LEFT", c.icon, "RIGHT", 6, 0)
        c.val = c:CreateFontString(nil, "OVERLAY")
        c.val:SetFont(seasonFrame.fontPath, 14, "OUTLINE")
        c.val:SetWordWrap(false)
        c.wk = c:CreateFontString(nil, "OVERLAY")
        c.wk:SetFont(seasonFrame.fontPath, 12, "OUTLINE")
        c.wk:SetWordWrap(false)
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

-- 이름 줄이기: 문장은 등급명만, 장인 기개는 전문기술명만, 나머지는 표에서
local SEASON_SHORT = {
    ["고뇌의 잔여물"] = "잔여물", ["고통의 잔재"] = "잔재", ["둔둔의 조각"] = "둔둔", ["둥둥의 파편"] = "둥둥",
    ["복원된 금고 열쇠"] = "금고 열쇠", ["금고 열쇠 파편"] = "열쇠 파편", ["지하의 주화"] = "주화",
    ["정순한 마나 수정"] = "마나 수정", ["이슬 머금은 마나 결정"] = "마나 결정", ["공허불빛 이회토"] = "이회토",
    ["공허빛 말암돌"] = "말암돌", ["새벽빛 마나용제"] = "마나용제", ["빛나는 불꽃 가루"] = "불꽃 가루",
    ["광휘의 불꽃"] = "광휘", ["차오르는 비전력"] = "비전력", ["혼돈의 공허핵"] = "혼돈 핵", ["성운의 공허핵"] = "성운 핵",
}
function SGSX.SeasonShortName(name)
    if not name then return "?" end
    if SEASON_SHORT[name] then return SEASON_SHORT[name] end
    local n = name:gsub(" ?여명의 ?문장$", ""):gsub(" ?여명문장$", ""):gsub(" ?문장$", "")
    if n ~= name and n ~= "" then return n end
    local prof = name:match("^장인 (.+)의 기개$")
    if prof then return prof end
    return name
end

-- 칸 하나를 채움: [아이콘] 이름 ........ 수량  (주 n/한도)
-- 이름/수량/주간 표시를 따로 돌려줘서 세로로 칸이 딱 맞게 정렬됨
-- 색: 이름은 기본 연한 흰색(문장류는 등급색), 0개면 회색, 최대치면 주황, 주간 한도 달성이면 수량이 초록
local function FillSeasonCell(c, id, iconSize, qualityName)
    local sizes = SpecGearSwapDB.seasonFontSize or {}
    local fs = sizes[activeSeasonView] or 14
    local fp = seasonFrame.fontPath
    c.text:SetFont(fp, fs, "OUTLINE")
    c.val:SetFont(fp, fs, "OUTLINE")
    c.wk:SetFont(fp, math.max(fs - 2, 9), "OUTLINE")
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
        c.text:SetText(tostring(lookupID)); c.val:SetText(""); c.wk:SetText("")
        return (c.text:GetStringWidth() or 0), 0, 0
    end
    c.icon:SetTexture(info.iconFileID)
    local q = info.quantity or 0
    local nameHex = "ffe6e6e6"
    if qualityName then
        local qc = ITEM_QUALITY_COLORS and info.quality and ITEM_QUALITY_COLORS[info.quality]
        if qc and qc.r then
            nameHex = ("ff%02x%02x%02x"):format(math.floor(qc.r * 255 + 0.5), math.floor(qc.g * 255 + 0.5), math.floor(qc.b * 255 + 0.5))
        end
    end
    local valHex = qualityName and nameHex or "ffffffff"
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
        nameHex, valHex = "ff777777", "ff777777"
    elseif (info.maxQuantity or 0) > 0 and q >= info.maxQuantity then
        nameHex, valHex = "ffff8800", "ffff8800"
    end
    if weeklyDone and colorOn then valHex = "ff55ff55" end
    local showNames = SpecGearSwapDB.seasonNames ~= false
    local shown = info.name or "?"
    if SpecGearSwapDB.seasonShort ~= false then shown = SGSX.SeasonShortName(shown) end
    if showNames then
        c.text:SetText(("|c%s%s|r"):format(nameHex, shown))
    else
        c.text:SetText("")
    end
    c.val:SetText(("|c%s%s|r"):format(valHex, FormatNumber(q)))
    if weeklyRaw then
        if SpecGearSwapDB.seasonShort ~= false then weeklyRaw = weeklyRaw:gsub("^%(주 ", "("):gsub("^%(", "(") end
        c.wk:SetText(("|c%s%s|r"):format((weeklyDone and colorOn) and "ff55ff55" or "ff9a9a9a", weeklyRaw))
    else
        c.wk:SetText("")
    end
    return (showNames and (c.text:GetStringWidth() or 0) or 0), (c.val:GetStringWidth() or 0), (c.wk:GetStringWidth() or 0)
end

-- 칸 안의 이름/수량/주간 위치를 열 폭에 맞춰 잡고, 칸의 전체 폭을 돌려줌 (수량은 오른쪽 정렬)
function SGSX.PlaceSeasonCell(c, iconSize, nameW, valW, wkW)
    c.text:Show(); c.wk:Show()
    c.icon:ClearAllPoints(); c.icon:SetPoint("LEFT", 0, 0)
    c.text:ClearAllPoints(); c.text:SetPoint("LEFT", c.icon, "RIGHT", 6, 0)
    -- 수량은 칸의 오른쪽 끝에 붙이고(주간 표시가 있으면 그 앞), 주간 표시는 맨 오른쪽: 칸 폭이 늘어나면 이름만 왼쪽에 남음
    local wkBlock = (wkW > 0) and (wkW + 2 + 8) or 0
    c.val:ClearAllPoints(); c.val:SetPoint("RIGHT", c, "RIGHT", -wkBlock, 0)
    c.val:SetWidth(valW + 2); c.val:SetJustifyH("RIGHT")
    c.wk:ClearAllPoints(); c.wk:SetPoint("RIGHT", c, "RIGHT", 0, 0)
    c.wk:SetWidth(wkW + 2); c.wk:SetJustifyH("RIGHT")
    return iconSize + 6 + ((nameW > 0) and (nameW + 14) or 0) + valW + 2 + wkBlock
end

-- 오늘의 풍요 구렁 (한밤 4개 지역의 구렁 중 지도에 "풍요" 표시가 붙은 것)
local DELVE_ZONES = { 2395, 2437, 2413, 2405, 2424, 2393 } -- 영원노래 숲, 줄아만, 하란다르, 공허폭풍, 쿠엘다나스 섬, 실버문
local DELVE_ZONE_SET = {}
for _, m in ipairs(DELVE_ZONES) do DELVE_ZONE_SET[m] = true end
local function ZoneOfMap(mapID)
    for _ = 1, 6 do
        if not mapID then return nil end
        if DELVE_ZONE_SET[mapID] then return mapID end
        local mi = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
        if not mi or not mi.parentMapID or mi.parentMapID == 0 then return nil end
        mapID = mi.parentMapID
    end
end
-- 이름으로 지역을 이미 아는 구렁 (게임이 다른 지역 질의에도 같이 돌려주는 경우가 있어서 이름으로 바로잡음)
local KNOWN_DELVE_ZONE = {
    ["어둠의 은거처"] = 2395,   -- 영원노래 숲
    ["아탈아만"] = 2437,        -- 줄아만
    ["황혼의 납골당"] = 2437,   -- 줄아만
    ["기억의 만"] = 2413,       -- 하란다르
    ["응어리의 구덩이"] = 2413, -- 하란다르
    ["태양학살자 성소"] = 2405, -- 공허폭풍
    ["무리해 광장"] = 2424,     -- 쿠엘다나스 섬
}
local DELVE_ZONE_COLOR = {
    [2395] = { 0.55, 0.90, 0.45 }, -- 영원노래 숲
    [2437] = { 1.00, 0.62, 0.25 }, -- 줄아만
    [2413] = { 0.35, 0.95, 0.75 }, -- 하란다르
    [2405] = { 0.78, 0.55, 1.00 }, -- 공허폭풍
    [2424] = { 1.00, 0.85, 0.35 }, -- 쿠엘다나스 섬
    [2393] = { 1.00, 0.45, 0.45 }, -- 실버문
}
local function IsBountifulPOI(info)
    if not info then return false end
    local a = info.atlasName and info.atlasName:lower() or ""
    if a:find("bountiful", 1, true) or a:find("abundan", 1, true) then return true end
    return false
end
-- 구렁이 실제로 어느 지역 것인지: 이름 표 -> 지도 위치 판별 -> 질의한 지역 순으로 결정
local function ResolveDelveZone(queryMap, name, pos)
    local known = KNOWN_DELVE_ZONE[name]
    if known then return known, true end
    if pos and pos.x and pos.y and C_Map and C_Map.GetMapInfoAtPosition then
        local okH, mi = pcall(C_Map.GetMapInfoAtPosition, queryMap, pos.x, pos.y)
        if okH and mi and mi.mapID then
            local z = ZoneOfMap(mi.mapID)
            if z then return z, (z == queryMap) end
        end
    end
    return queryMap, true
end
local function CollectDelves()
    local all, byKey = {}, {}
    if not (C_AreaPoiInfo and C_AreaPoiInfo.GetDelvesForMap and C_AreaPoiInfo.GetAreaPOIInfo) then return all end
    for _, mapID in ipairs(DELVE_ZONES) do
        local okM, ids = pcall(C_AreaPoiInfo.GetDelvesForMap, mapID)
        if okM and type(ids) == "table" then
            for _, poiID in ipairs(ids) do
                local okI, info = pcall(C_AreaPoiInfo.GetAreaPOIInfo, mapID, poiID)
                if okI and info then
                    local name = info.name or "?"
                    local zoneID, selfOk = ResolveDelveZone(mapID, name, info.position)
                    local mi = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(zoneID)
                    local entry = { mapID = zoneID, queryMap = mapID, poiID = poiID, zone = mi and mi.name or tostring(zoneID), name = name, atlas = info.atlasName, bountiful = IsBountifulPOI(info), x = info.position and info.position.x, y = info.position and info.position.y, selfOk = selfOk }
                    -- 같은 구렁이 여러 지역 질의에서 중복으로 오면 하나만 (자기 지역에서 온 것을 우선)
                    local key = name .. "|" .. zoneID
                    local idx = byKey[key]
                    if not idx then
                        all[#all + 1] = entry
                        byKey[key] = #all
                    elseif selfOk and not all[idx].selfOk then
                        all[idx] = entry
                    end
                end
            end
        end
    end
    return all
end
local delveCache, delveTotal  -- 지도 정보가 바뀔 때만 다시 읽음 (화폐 변동마다 읽지 않음)
local function InvalidateDelves() delveCache = nil end
local function BountifulDelves()
    if delveCache then return delveCache, delveTotal end
    local all = CollectDelves()
    local out = {}
    for _, d in ipairs(all) do if d.bountiful then out[#out + 1] = d end end
    if #all > 0 then delveCache, delveTotal = out, #all end
    return out, #all
end
-- 다녀온 구렁 기록: 구렁 안에 들어가면 (들어가기 직전 지역 + 구렁 이름)으로 오늘 기록. 일일 초기화 때 자동으로 비워짐
local lastDelveZone
local function DelveVisitedStore()
    SpecGearSwapDB.delveVisited = SpecGearSwapDB.delveVisited or {}
    local who = (UnitName("player") or "?") .. "-" .. (GetRealmName() or "")
    local untilReset = (C_DateAndTime and C_DateAndTime.GetSecondsUntilDailyReset and C_DateAndTime.GetSecondsUntilDailyReset()) or 0
    local dayKey = math.floor((GetServerTime() + untilReset + 1800) / 3600)
    local t = SpecGearSwapDB.delveVisited[who]
    if not t or t.day ~= dayKey then
        t = { day = dayKey, v = {} }
        SpecGearSwapDB.delveVisited[who] = t
    end
    return t.v
end
local delveDbg = {}
-- 구렁 밖에 있을 때는 마지막으로 있던 지역만 기억 (들어간 것만으로는 다녀옴으로 치지 않음)
local function TrackDelveVisit()
    local inInst, itype = IsInInstance()
    if not inInst or itype == "none" then
        local m = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
        local z = m and ZoneOfMap(m)
        if z then lastDelveZone = z end
    end
end
-- 구렁을 끝까지 클리어했을 때(시나리오 완료)만 다녀옴으로 기록
local function MarkDelveDone(src)
    local inInst, itype = IsInInstance()
    delveDbg.last = tostring(src) .. " / 인스턴스 종류=" .. tostring(itype)
    if inInst and itype == "scenario" then
        local name = GetInstanceInfo()
        if name and name ~= "" then
            DelveVisitedStore()[(lastDelveZone or 0) .. "|" .. name] = true
            delveDbg.marked = name
        end
    end
end
-- 직접 바꾸기: 구렁 줄을 Shift+클릭
local function ToggleDelveDone(d)
    local v = DelveVisitedStore()
    local key = d.mapID .. "|" .. d.name
    if v[key] or v["0|" .. d.name] then v[key] = nil; v["0|" .. d.name] = nil else v[key] = true end
end

SLASH_HBDELVE1 = "/hbdelve"
SlashCmdList["HBDELVE"] = function()
    local all = CollectDelves()
    print("|cffffd100[한밤] 구렁 진단|r  찾은 구렁 수:", #all)
    for _, d in ipairs(all) do
        print(("%s / %s  atlas=%s  풍요=%s  (질의 지역=%s)"):format(d.zone, d.name, tostring(d.atlas), tostring(d.bountiful), tostring(d.queryMap)))
    end
    local okV, v = pcall(DelveVisitedStore)
    if okV then for k in pairs(v) do print("오늘 다녀온 기록:", k) end end
    print("마지막 완료 이벤트:", tostring(delveDbg.last), " / 기록한 구렁:", tostring(delveDbg.marked))
end

-- 숫자/이름 갱신 + 배치: [탭] / 문장(세로 목록) / 시즌 자원(2열) / 풍요 구렁. 구역마다 제목+구분선, 수량은 오른쪽 정렬
function SGSX.SeasonLayout(targetW, boost)
    if not seasonFrame or not seasonTop then return end
    local R = 0 -- 늘릴 수 있는 줄 수 (남는 세로 공간을 나눠 줄 때 사용)
    local midnightEnabled = IsSeasonViewEnabled("midnight")
    if seasonFrame.tabs then
        seasonFrame.tabs.midnight:Hide() -- 탭 제거: 시즌이 하나뿐이라 공간만 차지함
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
    local fsz = (SpecGearSwapDB.seasonFontSize or {})[activeSeasonView] or 14
    local fp = seasonFrame.fontPath
    local cellIdx = 0
    local maxW = 200
    local y = 2

    -- 구역 사이 얇은 구분선 (글자 없음, 줄 폭은 맨 끝에서 전체 폭에 맞춤)
    local HD = seasonFrame.hd
    if not HD then HD = {}; seasonFrame.hd = HD end
    local hdUsed = 0
    local function Divider()
        hdUsed = hdUsed + 1
        local h = HD[hdUsed]
        if not h then
            h = { ln = seasonFrame:CreateTexture(nil, "ARTWORK") }
            h.ln:SetColorTexture(1, 0.82, 0, 0.45); h.ln:SetHeight(1)
            HD[hdUsed] = h
        end
        h.ln:ClearAllPoints(); h.ln:SetPoint("TOPLEFT", seasonFrame, "TOPLEFT", 0, -(y + 3))
        h.ln:Show()
        y = y + 10
    end

    -- 줄/칸 사이 얇은 구분선 (full=true 면 패널 전체 폭, 폭은 맨 끝에서 맞춤)
    local SP = seasonFrame.sp
    if not SP then SP = {}; seasonFrame.sp = SP end
    local spUsed = 0
    local function Sep(x, yy, w, h, full, alpha)
        spUsed = spUsed + 1
        local t = SP[spUsed]
        if not t then
            t = seasonFrame:CreateTexture(nil, "ARTWORK")
            SP[spUsed] = t
        end
        t:SetColorTexture(1, 1, 1, alpha or 0.09)
        t:ClearAllPoints(); t:SetPoint("TOPLEFT", seasonFrame, "TOPLEFT", x, -yy)
        t:SetSize(w or 1, h or 1)
        t.full = full or false
        t:Show()
    end
    local showNames = SpecGearSwapDB.seasonNames ~= false
    local GAP2 = 24
    -- 문장: 카드 한 줄 (아이콘 + 위 이름 / 아래 수량). 카드 폭은 패널 폭을 균등하게 나눔
    local function LayoutTiles(ids)
        local n, gapT, tileH = #ids, 10, 36 + boost
        local cells, nat = {}, 0
        for i, id in ipairs(ids) do
            cellIdx = cellIdx + 1
            local c = GetSeasonCell(cellIdx)
            local nw, vw = FillSeasonCell(c, id, 26, true)
            cells[i] = { c = c, vw = vw }
            nat = math.max(nat, 26 + 8 + math.max(nw, vw))
        end
        maxW = math.max(maxW, n * nat + (n - 1) * gapT)
        local tileW = targetW and math.floor((targetW - (n - 1) * gapT) / n) or nat
        for i, t in ipairs(cells) do
            local c = t.c
            c.icon:ClearAllPoints(); c.icon:SetPoint("LEFT", 0, 0)
            c.wk:Hide()
            c.val:SetWidth(t.vw + 2); c.val:SetJustifyH("LEFT")
            if showNames then
                c.text:Show()
                c.text:SetFont(fp, math.max(fsz - 3, 9), "OUTLINE")
                c.text:ClearAllPoints(); c.text:SetPoint("LEFT", c, "LEFT", 32, 9)
                c.val:ClearAllPoints(); c.val:SetPoint("LEFT", c, "LEFT", 32, -8)
            else
                c.text:Hide()
                c.val:ClearAllPoints(); c.val:SetPoint("LEFT", c.icon, "RIGHT", 6, 0)
            end
            c:SetSize(tileW, tileH)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", seasonFrame, "TOPLEFT", (i - 1) * (tileW + gapT), -y)
            c:Show()
            if i < n then Sep(i * tileW + (i - 1) * gapT + gapT / 2, y + 4, 1, tileH - 8, false, 0.12) end
        end
        y = y + tileH + 8
        R = R + 1
    end
    -- 시즌 자원: 2열, 열 폭을 패널 폭에 맞춰 늘림 (이름은 왼쪽, 수량은 열 오른쪽 끝에 정렬)
    local function LayoutGrid(ids, iconSize, rowH)
        local NC = 2
        local cols = { { n = 0, v = 0, w = 0 }, { n = 0, v = 0, w = 0 } }
        local list = {}
        for i, id in ipairs(ids) do
            cellIdx = cellIdx + 1
            local c = GetSeasonCell(cellIdx)
            local a, b, d = FillSeasonCell(c, id, iconSize, false)
            local col = ((i - 1) % NC) + 1
            local k = cols[col]
            k.n, k.v, k.w = math.max(k.n, a), math.max(k.v, b), math.max(k.w, d)
            list[i] = { cell = c, col = col, row = math.floor((i - 1) / NC) }
        end
        local nat = {}
        for col = 1, NC do
            local k = cols[col]
            nat[col] = iconSize + 6 + ((k.n > 0) and (k.n + 14) or 0) + k.v + 2 + ((k.w > 0) and (k.w + 10) or 0) + 10
        end
        local used = math.min(NC, #ids)
        maxW = math.max(maxW, (used == 2) and (nat[1] + nat[2] + GAP2) or nat[1])
        local colW = (used == 2 and targetW) and math.floor((targetW - GAP2) / 2) or nil
        local cw = { colW or nat[1], colW or nat[2] }
        local colX = { 0, cw[1] + GAP2 }
        for _, g in ipairs(list) do
            local k = cols[g.col]
            SGSX.PlaceSeasonCell(g.cell, iconSize, k.n, k.v, k.w)
            g.cell:SetSize(cw[g.col], rowH)
            g.cell:ClearAllPoints()
            g.cell:SetPoint("TOPLEFT", seasonFrame, "TOPLEFT", colX[g.col], -(y + g.row * rowH))
            g.cell:Show()
        end
        local rows = math.ceil(#ids / NC)
        for r = 1, rows - 1 do Sep(0, y + r * rowH, 1, 1, true, 0.07) end
        if used == 2 then Sep(cw[1] + GAP2 / 2, y + 2, 1, rows * rowH - 4, false, 0.12) end
        y = y + rows * rowH + 8
        R = R + rows
    end
    if #seasonTop > 0 then LayoutTiles(seasonTop) end
    if #seasonGrid > 0 then
        if #seasonTop > 0 then Divider() end
        LayoutGrid(seasonGrid, 20, SEASON_GRID_ROW_H + boost)
    end

    -- 맨 아래: 오늘의 풍요 구렁 (제목 + 같은 지역끼리 이어서 2열로 정렬). 다녀온 곳은 회색
    local D = seasonFrame.delve
    if not D then
        D = { rows = {} }
        D.line = seasonFrame:CreateTexture(nil, "ARTWORK")
        D.line:SetColorTexture(1, 0.82, 0, 0.28)
        D.line:SetHeight(1)
        D.icon = seasonFrame:CreateTexture(nil, "ARTWORK")
        D.title = seasonFrame:CreateFontString(nil, "OVERLAY")
        D.count = seasonFrame:CreateFontString(nil, "OVERLAY")
        D.empty = seasonFrame:CreateFontString(nil, "OVERLAY")
        seasonFrame.delve = D
    end
    local function HideDelve()
        D.line:Hide(); D.icon:Hide(); D.title:Hide(); D.count:Hide(); D.empty:Hide()
        SGSX.HideDelveItemButtons(seasonFrame)
        for _, r in ipairs(D.rows) do r:Hide() end
    end
    local function GetDelveLine(i)
        local r = D.rows[i]
        if r then return r end
        r = CreateFrame("Frame", nil, seasonFrame)
        r:RegisterForDrag("LeftButton")
        r:SetScript("OnDragStart", function() SeasonDragStart(seasonFrame) end)
        r:SetScript("OnDragStop", function() SeasonDragStop(seasonFrame) end)
        r.hl = r:CreateTexture(nil, "BACKGROUND")
        r.hl:SetAllPoints()
        r.hl:SetColorTexture(1, 1, 1, 0)
        r.dot = r:CreateTexture(nil, "ARTWORK")
        r.zone = r:CreateFontString(nil, "OVERLAY")
        r.zone:SetJustifyH("LEFT")
        r.txt = r:CreateFontString(nil, "OVERLAY")
        r.txt:SetJustifyH("LEFT")
        r:SetScript("OnEnter", function(self)
            if not self.data then return end
            self.hl:SetColorTexture(1, 1, 1, 0.08)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.data.name or "", 1, 0.82, 0)
            GameTooltip:AddLine(self.data.zone or "", 0.8, 0.8, 0.8)
            GameTooltip:AddLine(self.data.done and "오늘 다녀온 곳" or "아직 다녀오지 않음", self.data.done and 0.6 or 0.5, self.data.done and 0.6 or 1, self.data.done and 0.6 or 0.5)
            GameTooltip:AddLine("클릭: 지도에 길 안내 표시", 0.5, 1, 0.5)
            GameTooltip:AddLine("Shift+클릭: 다녀옴 표시 바꾸기", 0.5, 0.8, 1)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function(self)
            self.hl:SetColorTexture(1, 1, 1, 0)
            GameTooltip:Hide()
        end)
        r:SetScript("OnMouseUp", function(self)
            local dd = self.data
            if dd and IsShiftKeyDown() then
                pcall(ToggleDelveDone, dd)
                RefreshSeasonPanel()
                return
            end
            if not dd or not dd.x or not dd.y or not dd.mapID then return end
            local okW = pcall(function()
                C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(dd.mapID, dd.x, dd.y))
                if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
            end)
            if okW then print("|cffffd100[한밤]|r " .. dd.zone .. " : " .. dd.name .. " 길 안내를 표시했습니다.") end
        end)
        D.rows[i] = r
        return r
    end
    local delveLineW
    if SpecGearSwapDB.seasonDelves == false then
        HideDelve()
        y = y - 8
    else
        local rowH = fsz + 8 + boost
        local y0 = y
        local okD, list = pcall(BountifulDelves)
        if not okD or type(list) ~= "table" then list = {} end
        local okV, visited = pcall(DelveVisitedStore)
        if not okV then visited = {} end

        -- 다녀온 곳 표시 + 남은 곳 수
        local remain = 0
        for _, d in ipairs(list) do
            d.done = visited[d.mapID .. "|" .. d.name] or visited["0|" .. d.name] or false
            if not d.done then remain = remain + 1 end
        end

        -- 제목 줄: [아이콘] 풍요로운 구덩이   남은 N곳
        D.line:ClearAllPoints()
        D.line:SetPoint("TOPLEFT", seasonFrame, "TOPLEFT", 0, -(y0 + 3))
        D.line:Show()
        local isz = fsz + 4
        D.icon:SetSize(isz, isz)
        D.icon:ClearAllPoints()
        D.icon:SetPoint("TOPLEFT", seasonFrame, "TOPLEFT", 0, -(y0 + 10))
        local okA = pcall(D.icon.SetAtlas, D.icon, "delves-bountiful")
        if not okA then D.icon:SetColorTexture(1, 0.82, 0, 0.9) end
        D.icon:Show()
        D.title:SetFont(fp, fsz, "OUTLINE")
        D.title:SetText("|cffffd100풍요로운 구덩이|r")
        D.title:ClearAllPoints()
        D.title:SetPoint("LEFT", D.icon, "RIGHT", 6, 0)
        D.title:Show()
        D.count:SetFont(fp, fsz - 2, "OUTLINE")
        if #list == 0 then
            D.count:SetText("")
        elseif remain > 0 then
            D.count:SetText("|cffbbbbbb남은 |r|cffffd100" .. remain .. "|r|cffbbbbbb곳|r")
        else
            D.count:SetText("|cff888888모두 다녀옴|r")
        end
        D.count:ClearAllPoints()
        D.count:SetPoint("LEFT", D.title, "RIGHT", 10, 0)
        D.count:Show()
        local headW = isz + 6 + (D.title:GetStringWidth() or 0) + 10 + (D.count:GetStringWidth() or 0)
        headW = headW + SGSX.DelveItemButtons(seasonFrame, D.count, fp, fsz)
        local rowsTop = y0 + 10 + isz + 6

        -- 지역 순서대로 2열: 각 열 안에서 [지역] [구렁 이름] 이 세로로 맞춰짐
        local ordered = {}
        for _, mapID in ipairs(DELVE_ZONES) do
            for _, d in ipairs(list) do
                if d.mapID == mapID then ordered[#ordered + 1] = d end
            end
        end
        local COLS, COL_GAP = 2, 24 -- 2열 배치
        local zoneW, nameW = { 0, 0 }, { 0, 0 }
        local nRows = math.ceil(#ordered / COLS)
        for i, d in ipairs(ordered) do
            local r = GetDelveLine(i)
            r.zone:SetFont(fp, fsz, "OUTLINE")
            r.txt:SetFont(fp, fsz, "OUTLINE")
            r.data = d
            r:EnableMouse(true)
            r.dot:Hide()
            SGSX.PassRight(r)
            r.hl:SetColorTexture(1, 1, 1, 0)
            local col = DELVE_ZONE_COLOR[d.mapID] or { 1, 1, 1 }
            local hex = ("ff%02x%02x%02x"):format(math.floor(col[1] * 255 + 0.5), math.floor(col[2] * 255 + 0.5), math.floor(col[3] * 255 + 0.5))
            if d.done then
                r.zone:SetText("|cff737373" .. d.zone .. "|r")
                r.txt:SetText("|cff737373" .. d.name .. "|r")
            else
                r.zone:SetText("|c" .. hex .. d.zone .. "|r")
                r.txt:SetText("|cffffffff" .. d.name .. "|r")
            end
            local c = (i - 1) % COLS + 1
            zoneW[c] = math.max(zoneW[c], r.zone:GetStringWidth() or 0)
            nameW[c] = math.max(nameW[c], r.txt:GetStringWidth() or 0)
        end
        local colX, colW, rowsW = {}, {}, 0
        for c = 1, COLS do
            colW[c] = zoneW[c] > 0 and (4 + zoneW[c] + 14 + nameW[c] + 6) or 0
            colX[c] = rowsW
            if colW[c] > 0 then rowsW = rowsW + colW[c] + (c < COLS and #ordered > c and COL_GAP or 0) end
        end
        for i, d in ipairs(ordered) do
            local r = D.rows[i]
            local c = (i - 1) % COLS + 1
            local line = math.floor((i - 1) / COLS)
            r:SetSize(colW[c], rowH)
            r.zone:ClearAllPoints(); r.zone:SetPoint("LEFT", 4, 0)
            r.txt:ClearAllPoints(); r.txt:SetPoint("LEFT", 4 + zoneW[c] + 14, 0)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", seasonFrame, "TOPLEFT", colX[c], -(rowsTop + line * rowH))
            r:Show()
        end
        for line = 1, nRows - 1 do Sep(0, rowsTop + line * rowH, 1, 1, true, 0.07) end
        for i = #ordered + 1, #D.rows do D.rows[i]:Hide() end

        if #list == 0 then
            D.empty:SetFont(fp, fsz - 2, "OUTLINE")
            D.empty:SetText("|cff999999아직 확인되지 않음 · 지도를 한 번 열어보세요|r")
            D.empty:ClearAllPoints()
            D.empty:SetPoint("TOPLEFT", seasonFrame, "TOPLEFT", 4, -(rowsTop + 2))
            D.empty:Show()
            rowsW = (D.empty:GetStringWidth() or 0) + 6
            y = rowsTop + rowH
        else
            D.empty:Hide()
            y = rowsTop + nRows * rowH
        end
        maxW = math.max(maxW, headW, rowsW)
        R = R + math.max(nRows, 1)
        delveLineW = true
    end

    -- 구분선/탭 줄 폭을 전체 폭에 맞춤
    local W = math.max(maxW, targetW or 0)
    for i = 1, spUsed do if SP[i].full then SP[i]:SetWidth(W) end end
    for i = spUsed + 1, #SP do SP[i]:Hide() end
    for i = 1, hdUsed do HD[i].ln:SetWidth(W) end
    for i = hdUsed + 1, #HD do HD[i].ln:Hide() end
    if delveLineW then D.line:SetWidth(W) end
    for i = cellIdx + 1, #seasonFrame.cells do seasonFrame.cells[i]:Hide() end
    seasonFrame:SetSize(W, math.max(SEASON_GRID_ROW_H, y + 2))
    seasonFrame:SetAlpha(SpecGearSwapDB.seasonAlpha or 1)
    -- 캐릭터창에 붙어 있고 내용이 더 짧으면, 배경판 아래 끝을 캐릭터창 아래 끝에 맞춤 (위·아래 선이 딱 맞음)
    local bg, af = seasonFrame.bg, seasonFrame.anchorFrame
    if bg then
        bg:ClearAllPoints()
        bg:SetPoint("TOPLEFT", seasonFrame, "TOPLEFT", -10, 8)
        if seasonFrame.docked and af and af.GetHeight and (af:GetHeight() or 0) > (y + 8) then
            bg:SetPoint("TOPRIGHT", seasonFrame, "TOPRIGHT", 10, 8)
            bg:SetPoint("BOTTOM", af, "BOTTOM", 0, 0)
        else
            bg:SetPoint("BOTTOMRIGHT", seasonFrame, "BOTTOMRIGHT", 10, -8)
        end
    end
    return maxW, y, R
end

-- ===== 은혜(보물 추적자의 은혜) / 봉화(희망의 봉화): 가방 보유 · 이번 주 사용 · 이번 주 획득 (제목 줄 표시) =====
do
    local ITEMS = {
        { key = "bounty", label = "은혜", ids = { 252415, 274374 }, name = "보물 추적자의 은혜" },
        { key = "beacon", label = "봉화", ids = {}, name = "희망의 봉화" }, -- 아이템 번호 대신 이름으로 가방에서 찾음
    }

    local function Store()
        SpecGearSwapDB.delveItemUsed = SpecGearSwapDB.delveItemUsed or {}
        local who = (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
        SpecGearSwapDB.delveItemUsed[who] = SpecGearSwapDB.delveItemUsed[who] or {}
        return SpecGearSwapDB.delveItemUsed[who]
    end

    local function WeekEnd()
        local left = C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset and C_DateAndTime.GetSecondsUntilWeeklyReset()
        return time() + (left or 7 * 86400)
    end
    local function SetGot(key)   -- 이번 주 획득함 (주간 초기화까지 기억)
        Store()[key .. "Got"] = WeekEnd()
    end
    local function SetUsed(key, used)
        Store()[key] = used and WeekEnd() or nil
        if used then SetGot(key) end   -- 썼다면 이번 주에 획득한 것
    end

    -- 가방(0~5)에서 이름으로 아이템 찾기: 개수, 아이템 번호
    local function FindByName(name)
        local count, itemID = 0, nil
        if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then return 0, nil end
        for bag = 0, 5 do
            for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and info.itemID then
                    local nm = info.itemName
                    if not nm and info.hyperlink then nm = GetItemInfo(info.hyperlink) end
                    if nm == name then
                        count = count + (info.stackCount or 1)
                        itemID = itemID or info.itemID
                    end
                end
            end
        end
        return count, itemID
    end

    local function UseSpell(id)
        local get = (C_Item and C_Item.GetItemSpell) or GetItemSpell
        if not get then return nil end
        local _, spellID = get(id)
        return spellID
    end

    local function State(it)
        local count, itemID = 0, it.ids[1]
        for _, id in ipairs(it.ids) do
            local n = C_Item.GetItemCount(id) or 0
            if n > 0 then count, itemID = count + n, id end
        end
        if count == 0 and it.name then   -- 번호로 못 찾으면 이름으로 가방을 뒤짐
            local n, id = FindByName(it.name)
            if n > 0 then count, itemID = n, id end
        end
        if count > 0 and itemID then   -- 찾은 번호를 기억해 둠 (가방에 없을 때도 이름·아이콘 표시)
            Store()[it.key .. "ID"] = itemID
            SetGot(it.key)             -- 가방에 있으면 이번 주에 획득한 것
        end
        itemID = itemID or Store()[it.key .. "ID"]
        it.itemID = itemID
        -- 은혜는 사용 후 버프가 남아 있으면 사용한 것으로 기록
        if it.key == "bounty" then
            for _, id in ipairs(it.ids) do
                local sp = UseSpell(id)
                local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, sp or 0)
                if sp and ok and aura then SetUsed(it.key, true) end
            end
        end
        local used = (Store()[it.key] or 0) > time()
        local got = (Store()[it.key .. "Got"] or 0) > time()
        if it.quest and C_QuestLog.IsQuestFlaggedCompleted(it.quest) then got = true end
        return used, count, itemID, got
    end

    function SGSX.DelveItemButtons(parent, anchor, fp, size)
        parent.hbItems = parent.hbItems or {}
        local total, prev = 0, anchor
        for i, it in ipairs(ITEMS) do
            local b = parent.hbItems[i]
            if not b then
                b = CreateFrame("Button", nil, parent)
                b.icon = b:CreateTexture(nil, "ARTWORK")
                b.icon:SetPoint("LEFT")
                b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
                b.text = b:CreateFontString(nil, "OVERLAY")
                b.text:SetPoint("LEFT", b.icon, "RIGHT", 4, 0)
                b:RegisterForClicks("LeftButtonUp")
                b:SetScript("OnClick", function()
                    if not IsShiftKeyDown() then return end
                    SetUsed(it.key, not ((Store()[it.key] or 0) > time()))
                    GameTooltip:Hide()
                    RefreshSeasonPanel()
                end)
                b:SetScript("OnEnter", function(self)
                    local used, count, itemID, got = State(it)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetText((itemID and C_Item.GetItemNameByID(itemID)) or it.name or it.label, 1, 0.82, 0)
                    GameTooltip:AddLine(used and "이번 주 사용함" or "이번 주 사용 기록 없음", 1, 1, 1)
                    GameTooltip:AddLine("가방 보유: " .. count .. "개", 0.8, 0.8, 0.8)
                    GameTooltip:AddLine(got and "이번 주 획득함" or "이번 주 획득 기록 없음", 0.8, 0.8, 0.8)
                    GameTooltip:AddLine("Shift+클릭: 사용함 표시 바꾸기", 0.5, 0.8, 1)
                    GameTooltip:Show()
                end)
                b:SetScript("OnLeave", function() GameTooltip:Hide() end)
                parent.hbItems[i] = b
            end
            local used, count, itemID, got = State(it)
            local state
            if used then state = "|cff888888사용함|r"
            elseif count > 0 then state = "|cff40ff40미사용" .. (count > 1 and (" " .. count) or "") .. "|r"
            elseif got then state = "|cffe0b050없음·획득|r"
            else state = "|cffbbbbbb미획득|r" end
            b.icon:SetSize(size + 2, size + 2)
            b.icon:SetTexture((itemID and C_Item.GetItemIconByID(itemID)) or 134400)
            b.icon:SetDesaturated(used or count == 0)
            b.text:SetFont(fp, size - 2, "OUTLINE")
            b.text:SetText(it.label .. " " .. state)
            local w = size + 6 + (b.text:GetStringWidth() or 0)
            b:SetSize(w, size + 4)
            b:ClearAllPoints()
            b:SetPoint("LEFT", prev, "RIGHT", 12, 0)
            b:Show()
            total, prev = total + 12 + w, b
        end
        return total
    end

    function SGSX.HideDelveItemButtons(parent)
        for _, b in ipairs(parent.hbItems or {}) do b:Hide() end
    end

    local f = CreateFrame("Frame")
    f:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    f:RegisterEvent("BAG_UPDATE_DELAYED")
    f:SetScript("OnEvent", function(_, event, _, _, spellID)
        if not SpecGearSwapDB then return end
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            if not spellID or (issecretvalue and issecretvalue(spellID)) then return end
            local hit = false
            for _, it in ipairs(ITEMS) do
                local cand = {}
                for _, id in ipairs(it.ids) do cand[#cand + 1] = id end
                local sid = Store()[it.key .. "ID"]
                if sid then cand[#cand + 1] = sid end
                if it.itemID then cand[#cand + 1] = it.itemID end
                for _, id in ipairs(cand) do
                    if UseSpell(id) == spellID then SetUsed(it.key, true); hit = true end
                end
            end
            if not hit then return end
        else
            for _, it in ipairs(ITEMS) do pcall(State, it) end   -- 가방에 들어온 것 기록
        end
        if seasonFrame and seasonFrame:IsShown() then RefreshSeasonPanel() end
    end)
end

-- 3단계 배치: (1) 자연 폭 측정 -> (2) 그 폭에 맞춰 칸 늘리기 -> (3) 캐릭터창이 더 길면 남는 세로 공간을 줄 간격으로 나눠 채움
RefreshSeasonPanel = function()
    if not seasonFrame or not seasonTop then return end
    local nat = SGSX.SeasonLayout(nil, 0)
    if not nat then return end
    local _, y, R = SGSX.SeasonLayout(nat, 0)
    local af = seasonFrame.anchorFrame
    if seasonFrame.docked and af and af.GetHeight and R and R > 0 then
        local boost = math.min(14, math.floor(((af:GetHeight() or 0) - 16 - y) / R))
        if boost > 0 then SGSX.SeasonLayout(nat, boost) end
    end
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
        local free = SpecGearSwapDB.seasonFree
        seasonFrame.anchorFrame = anchor
        seasonFrame.docked = not (free and free.point)
        if seasonFrame.docked then
            seasonFrame:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 12, -8) -- 배경판(왼쪽 -10, 위 +8)이 캐릭터창 위/오른쪽 선에 딱 붙도록
        else
            seasonFrame:SetPoint(free.point, UIParent, free.relPoint or free.point, free.x or 0, free.y or 0)
        end
        if not seasonHooked[anchorName] then
            seasonHooked[anchorName] = true
            anchor:HookScript("OnShow", SyncSeasonVisibility)
            anchor:HookScript("OnHide", SyncSeasonVisibility)
        end
    else
        seasonFrame.docked = false
        seasonFrame.anchorFrame = nil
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
            seasonEvents:SetScript("OnEvent", function(_, event)
                if event == "AREA_POIS_UPDATED" or event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then InvalidateDelves() end
                if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then pcall(TrackDelveVisit) end
                if event == "SCENARIO_COMPLETED" then pcall(MarkDelveDone, event) end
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
        pcall(seasonEvents.RegisterEvent, seasonEvents, "AREA_POIS_UPDATED")
        pcall(seasonEvents.RegisterEvent, seasonEvents, "PLAYER_ENTERING_WORLD")
        pcall(seasonEvents.RegisterEvent, seasonEvents, "ZONE_CHANGED_NEW_AREA")
        pcall(seasonEvents.RegisterEvent, seasonEvents, "SCENARIO_COMPLETED")
        pcall(TrackDelveVisit)
        PlaceSeasonFrame()
        local hasCachedCurrencies = seasonTop and (#seasonTop > 0 or #seasonGrid > 0)
        if hasCachedCurrencies then
            RefreshSeasonPanel()
        else
            RescanSeason()
        end
    else
        if seasonEvents then seasonEvents:UnregisterEvent("CURRENCY_DISPLAY_UPDATE"); pcall(seasonEvents.UnregisterEvent, seasonEvents, "AREA_POIS_UPDATED"); pcall(seasonEvents.UnregisterEvent, seasonEvents, "PLAYER_ENTERING_WORLD"); pcall(seasonEvents.UnregisterEvent, seasonEvents, "ZONE_CHANGED_NEW_AREA"); pcall(seasonEvents.UnregisterEvent, seasonEvents, "SCENARIO_COMPLETED") end
        if seasonFrame then seasonFrame:Hide() end
    end
end

-- ===== 대상 거리 표시 / 애드온 메모리 표시 =====
-- [거리] 대상(적)과의 거리를 숫자로 표시. 공격 사거리(근접/원거리)는 직업·특성으로 자동 판별.
--   색: 공격거리 안 = 흰색 / 조금 벗어남 = 주황 / 멀리 벗어남 = 빨강 (색·크기·고정/해제는 설정창)
--   거리 측정 방법 (위에서부터 시도, 한밤(12.0)에서 막히면 다음 방법으로 넘어감):
--     1) UnitDistanceSquared("target") 로 정확한 거리 (이 서버에서 되면 가장 정확)
--     2) 스펠북의 공격 주문 사거리로 "N~M미터 사이" 범위 추정 (사거리는 게임에서 읽음 → 패치로 바뀌어도 따라감)
--     3) 상호작용 거리(10/11/28미터) - 전투 중에는 게임이 막아서 비전투 때만 사용
--   전투 중 "비밀값"으로 막힌 결과는 쓰지 않고 건너뜀. 문제가 있으면 /hb range debug 로 어느 방법이 되는지 확인.
-- [메모리] 애드온 메모리 총량 표시 + 마우스를 올리면 상위 N개 목록, 클릭하면 메모리 정리(가비지 컬렉션).
-- 모든 게임 API 호출은 pcall로 감싸고, 새 전역/최상위 로컬을 늘리지 않으려고 SGSX 테이블과 함수 내부 로컬만 씀.
do
local rangeOK, rangeErr = pcall(function()
    local fontPath = select(1, GameFontNormal:GetFont())
    local function DBR() SpecGearSwapDB = SpecGearSwapDB or {}; return SpecGearSwapDB end
    local function Secret(v) return issecretvalue and issecretvalue(v) or false end
    local function SafeCall(f, ...)
        if not f then return nil end
        local ok, a, b = pcall(f, ...)
        if not ok then return nil end
        return a, b
    end
    local function Msg(s) print("|cff00ff00[한밤나는한방]|r " .. s) end

    ---------------------------------------------------------------- 색상 저장/조회
    local DEF_COL = { near = { 1, 1, 1 }, mid = { 1, 0.5, 0 }, far = { 1, 0.15, 0.15 } }
    function SGSX.RangeGetColor(key)
        local t = DBR().rangeColors
        local c = t and t[key]
        if type(c) == "table" and c[1] and c[2] and c[3] then return c[1], c[2], c[3] end
        local d = DEF_COL[key] or DEF_COL.near
        return d[1], d[2], d[3]
    end
    function SGSX.RangeSetColor(key, r, g, b)
        local db = DBR()
        db.rangeColors = db.rangeColors or {}
        if r then db.rangeColors[key] = { r, g, b } else db.rangeColors[key] = nil end
        if SGSX.RangeRefreshLook then SGSX.RangeRefreshLook() end
    end

    ---------------------------------------------------------------- 공격 사거리 판별
    -- 근접 전문화 목록 (전문화 ID). 여기에 없는 전문화는 원거리로 취급. 안 맞으면 설정창에서 직접 고를 수 있음.
    local MELEE_SPECS = {
        [250] = true, [251] = true, [252] = true,   -- 죽음의 기사
        [577] = true, [581] = true,                 -- 악마사냥꾼 (파멸/복수)
        [103] = true, [104] = true,                 -- 드루이드 (야성/수호)
        [255] = true,                               -- 사냥꾼 (생존)
        [268] = true, [269] = true,                 -- 수도사 (양조/풍운)
        [66] = true, [70] = true,                   -- 성기사 (보호/징벌)
        [259] = true, [260] = true, [261] = true,   -- 도적
        [263] = true,                               -- 주술사 (고양)
        [71] = true, [72] = true, [73] = true,      -- 전사
    }
    local function IsMelee()
        local mode = DBR().rangeMode
        if mode == "melee" then return true end
        if mode == "ranged" then return false end
        local idx = GetSpecialization()
        local specID = idx and GetSpecializationInfo(idx)
        return (specID ~= nil) and (MELEE_SPECS[specID] == true)
    end

    ---------------------------------------------------------------- 주문 사거리 검사기
    local cand, active = {}, {}      -- cand: 스펠북 후보 / active: 대상에 실제로 쓸 수 있는 것으로 확인된 주문(사거리 순)
    local gen, validatedGen, validatedHostile = 0, -1, nil
    local scanned, needRetry, lastValidate = false, false, 0
    local derivedRanged = 40         -- 원거리 공격 사거리 (확인된 주문 중 최대 사거리, 40미터 초과 제외)
    local INTERACT = { { interact = 3, r = 10 }, { interact = 2, r = 11 }, { interact = 4, r = 28 } }

    local function SpellInRangeFn()
        return (C_Spell and C_Spell.IsSpellInRange) or IsSpellInRange
    end

    local function ScanSpellbook()
        wipe(cand)
        local seen = {}
        local function add(id)
            if not id or seen[id] then return end
            seen[id] = true
            local minR, maxR
            if C_Spell and C_Spell.GetSpellInfo then
                local si = SafeCall(C_Spell.GetSpellInfo, id)
                if type(si) == "table" then minR, maxR = si.minRange, si.maxRange end
            end
            minR, maxR = tonumber(minR) or 0, tonumber(maxR) or 0
            -- 최소 사거리가 있는 주문은 "가까워서 못 쓰는 것"과 "멀어서 못 쓰는 것"이 섞여서 제외
            -- 사거리 0 = 근접 주문 후보 (대상에 쓰이는지는 아래 Validate에서 확인)
            if minR == 0 and maxR <= 100 then cand[#cand + 1] = { id = id, r = (maxR > 0) and maxR or 5, melee = (maxR == 0) } end
        end
        local SB = C_SpellBook
        if SB and SB.GetNumSpellBookSkillLines and SB.GetSpellBookSkillLineInfo and SB.GetSpellBookItemInfo then
            local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
            local spellType = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell
            local okN, nLines = pcall(SB.GetNumSpellBookSkillLines)
            if okN and nLines then
                for line = 1, nLines do
                    local okL, li = pcall(SB.GetSpellBookSkillLineInfo, line)
                    if okL and li and not li.offSpecID then
                        local first, cnt = li.itemIndexOffset or 0, li.numSpellBookItems or 0
                        for i = first + 1, first + cnt do
                            local okI, it = pcall(SB.GetSpellBookItemInfo, i, bank)
                            if okI and it and it.spellID and not it.isPassive and not it.isOffSpec
                                and (not spellType or not it.itemType or it.itemType == spellType) then
                                add(it.spellID)
                            end
                        end
                    end
                end
            end
        end
    end

    local function Probe(c)
        local r
        if c.interact then
            r = SafeCall(CheckInteractDistance, "target", c.interact)
        else
            r = SafeCall(SpellInRangeFn(), c.id, "target")
        end
        if Secret(r) then return nil end
        if r == nil then return nil end
        if r == true or r == 1 then return true end
        if r == false or r == 0 then return false end
        return nil
    end

    -- 지금 대상에게 실제로 쓸 수 있는 주문만 추림 (대상에 안 맞는 주문은 결과가 nil로 나옴)
    local function Validate(hostile)
        if not scanned then ScanSpellbook(); scanned = true end
        wipe(active)
        needRetry = false
        for _, c in ipairs(cand) do
            local r = SafeCall(SpellInRangeFn(), c.id, "target")
            if Secret(r) then
                needRetry = true            -- 전투 중 비밀값 → 나중에 다시 시도
            elseif r ~= nil then
                active[#active + 1] = c
            end
        end
        table.sort(active, function(a, b)
            if a.r ~= b.r then return a.r < b.r end
            return a.id < b.id
        end)
        local mx = 0
        for _, c in ipairs(active) do
            if not c.melee and c.r <= 40 and c.r > mx then mx = c.r end
        end
        derivedRanged = (mx > 0) and mx or 40
        validatedGen, validatedHostile, lastValidate = gen, hostile, GetTime()
    end

    -- 돌려주는 값: lower(이 거리보다는 멀다 = 사거리 밖 확인된 가장 큰 사거리), upper(이 거리 안이다, 없으면 nil)
    local function Bracket()
        local hostile = (SafeCall(UnitCanAttack, "player", "target") == true)
        if validatedGen ~= gen or validatedHostile ~= hostile or (needRetry and GetTime() - lastValidate > 2) then
            Validate(hostile)
        end
        local lower, upper, any = 0, nil, false
        local resolved = {}
        local function consider(c)
            if c.r > 100 or resolved[c.r] then return end
            local p = Probe(c)
            if p == nil then return end
            resolved[c.r] = true
            any = true
            if p then
                if not upper or c.r < upper then upper = c.r end
            elseif c.r > lower then
                lower = c.r
            end
        end
        for _, c in ipairs(active) do consider(c) end
        if not InCombatLockdown() then
            for _, c in ipairs(INTERACT) do consider(c) end
        end
        if not any then return nil end
        if upper and lower >= upper then lower = 0 end   -- 시야 등으로 결과가 엇갈릴 때
        if upper and upper > 100 then upper = nil end
        return lower, upper
    end

    local function Exact()
        if not UnitDistanceSquared then return nil end
        local d2, checked = SafeCall(UnitDistanceSquared, "target")
        if type(d2) ~= "number" or Secret(d2) or Secret(checked) then return nil end
        if checked == false then return nil end
        if checked == nil and d2 <= 0 then return nil end
        return math.sqrt(d2)
    end

    local function AttackRange()
        if IsMelee() then return 5, true end
        return derivedRanged, false
    end

    -- 돌려주는 값: 표시 글자, 상태("near"/"mid"/"far")
    local function Evaluate()
        local lower, upper = Bracket()          -- 먼저 불러야 사거리(derivedRanged)가 갱신됨
        local atk, melee = AttackRange()
        local margin = DBR().rangeMargin or 5
        local d = Exact()
        if not d and not lower then return "?", "near" end

        local state
        if upper and upper <= atk then
            state = "near"
        elseif d and d <= atk and (lower == nil or lower < atk) then
            state = "near"                       -- 주문 정보 없이 정확한 거리만 있을 때
        else
            local ref = d or lower or atk
            if d and lower and lower > d then ref = lower end   -- 사거리 밖 확정(주문)이 더 믿을 만함
            state = (ref < atk + margin) and "mid" or "far"
        end

        local text
        if d then
            text = ("%d m"):format(math.floor(d + 0.5))
        elseif upper then
            text = ("%d-%d m"):format(lower or 0, upper)
        else
            text = (">%d m"):format(lower or 0)
        end
        return text, state
    end

    ---------------------------------------------------------------- 표시 프레임
    local rf, acc, errPrinted = nil, 0, false
    local function IsLocked() return DBR().rangeLocked ~= false end

    local function Draw(text, state)
        local r, g, b = SGSX.RangeGetColor(state or "near")
        rf.text:SetTextColor(r, g, b)
        if rf.curText ~= text or rf.dirty then
            rf.text:SetText(text)
            rf.curText, rf.dirty = text, false
            rf:SetSize(math.max(60, (rf.text:GetStringWidth() or 0) + 20), math.max(24, (rf.text:GetStringHeight() or 0) + 10))
        end
    end

    local function UpdateFrame()
        if not rf then return end
        local db = DBR()
        local ok = UnitExists("target") and not UnitIsDead("target")
        if ok and db.rangeHostileOnly ~= false then
            local atk = SafeCall(UnitCanAttack, "player", "target")
            if not Secret(atk) and not atk then ok = false end
        end
        if ok then
            local text, state = Evaluate()
            Draw(text or "?", state or "near")
            rf:Show()
        elseif not IsLocked() then
            Draw("거리 (끌어서 이동)", "near")   -- 해제 상태에서는 대상이 없어도 위치를 잡을 수 있게 보여줌
            rf:Show()
        elseif db.rangeHideNoTarget == true then
            rf:Hide()
        else
            Draw("-", "near")                      -- 대상이 없어도 켜져 있다는 걸 알 수 있게 "-" 표시
            rf:Show()
        end
    end

    local function SafeUpdate()
        local ok, e = pcall(UpdateFrame)
        if not ok and not errPrinted then
            errPrinted = true
            Msg("|cffff0000거리 표시 오류:|r " .. tostring(e))
        end
    end

    local function ApplyLock()
        if not rf then return end
        local locked = IsLocked()
        rf:EnableMouse(not locked)
        SGSX.PassRight(rf)
        rf.bg:SetShown(not locked)
    end

    local function ApplyLook()
        if not rf then return end
        rf.text:SetFont(fontPath, DBR().rangeFont or 28, "OUTLINE")
        rf.dirty = true
    end

    local function CreateRangeFrame()
        rf = CreateFrame("Frame", "HanbamRangeFrame", UIParent)
        rf:SetFrameStrata("HIGH")
        rf:SetSize(120, 40)
        rf:SetMovable(true)
        rf:SetClampedToScreen(true)
        rf:RegisterForDrag("LeftButton")
        rf.bg = rf:CreateTexture(nil, "BACKGROUND")
        rf.bg:SetAllPoints()
        rf.bg:SetColorTexture(0.25, 0.85, 0.35, 0.22)
        rf.bg:Hide()
        rf.text = rf:CreateFontString(nil, "OVERLAY")
        rf.text:SetFont(fontPath, DBR().rangeFont or 28, "OUTLINE")
        rf.text:SetPoint("CENTER", 0, 0)
        rf:SetScript("OnDragStart", function(self) if not IsLocked() then self:StartMoving() end end)
        rf:SetScript("OnDragStop", function(self)
            self:StopMovingOrSizing()
            local point, _, relPoint, x, y = self:GetPoint()
            DBR().rangePos = { point = point, relPoint = relPoint, x = x, y = y }
        end)
        rf:SetScript("OnUpdate", function(self, elapsed)
            acc = acc + elapsed
            if acc < 0.1 then return end          -- 초당 10번만 갱신
            acc = 0
            SafeUpdate()
        end)
        rf:Hide()
    end

    local ev = CreateFrame("Frame")
    ev:SetScript("OnEvent", function(_, event)
        if event ~= "PLAYER_TARGET_CHANGED" and event ~= "PLAYER_ENTERING_WORLD" then
            gen = gen + 1                          -- 주문/특성이 바뀌면 후보를 다시 읽음
            scanned = false
        end
        SafeUpdate()
    end)

    function SGSX.RangeRefreshLook()
        if not rf then return end
        ApplyLook()
        SafeUpdate()
    end

    function SGSX.RangeResetPos()
        DBR().rangePos = nil
        if rf then PlaceInfoFrame(rf, "rangePos", -230) end
    end

    function SGSX.RangeApply()
        if DBR().rangeEnabled == true then
            if not rf then CreateRangeFrame() end
            PlaceInfoFrame(rf, "rangePos", -230)
            ApplyLock()
            ApplyLook()
            for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED",
                "PLAYER_SPECIALIZATION_CHANGED", "TRAIT_CONFIG_UPDATED" }) do
                pcall(ev.RegisterEvent, ev, e)      -- 한밤에서 이름이 바뀐 이벤트가 있어도 나머지는 계속 등록
            end
            gen = gen + 1
            scanned = false
            SafeUpdate()
        else
            if rf then rf:Hide() end
            ev:UnregisterAllEvents()
        end
    end

    -- /hb range debug : 어떤 측정 방법이 되는지 한눈에 확인
    function SGSX.RangeDebug()
        local function P(s) print("|cffffff00[거리 점검]|r " .. s) end
        if not UnitExists("target") then P("대상을 선택한 뒤 다시 입력하세요."); return end
        local d2, checked = SafeCall(UnitDistanceSquared, "target")
        P("UnitDistanceSquared: " .. ((Secret(d2) or Secret(checked)) and "비밀값(사용 불가)"
            or (tostring(d2) .. " / checked=" .. tostring(checked))))
        gen = gen + 1
        local lower, upper = Bracket()
        local atk, melee = AttackRange()
        P(("공격거리 %d미터 (%s) / 판별모드=%s / 전투중=%s"):format(atk, melee and "근접" or "원거리",
            tostring(DBR().rangeMode or "auto"), tostring(InCombatLockdown() and true or false)))
        P(("추정 범위: %s ~ %s미터 / 쓸 수 있는 주문 %d개 (후보 %d개)"):format(
            tostring(lower), tostring(upper), #active, #cand))
        local shown = 0
        for _, c in ipairs(active) do
            if shown >= 12 then break end
            local p = Probe(c)
            local name = (C_Spell and C_Spell.GetSpellName and SafeCall(C_Spell.GetSpellName, c.id)) or tostring(c.id)
            P(("  %d미터%s  %s  = %s"):format(c.r, c.melee and "(근접)" or "", tostring(name),
                (p == nil) and "알 수 없음" or (p and "사거리 안" or "사거리 밖")))
            shown = shown + 1
        end
        if not InCombatLockdown() then
            for _, c in ipairs(INTERACT) do
                local p = Probe(c)
                P(("  상호작용 %d미터  = %s"):format(c.r, (p == nil) and "알 수 없음" or (p and "안" or "밖")))
            end
        end
    end

    ---------------------------------------------------------------- 애드온 메모리 표시
    local memFrame, memTicker

    local function FmtMem(kb)
        kb = tonumber(kb) or 0
        if kb >= 1024 then return ("%.1f MB"):format(kb / 1024) end
        return ("%d KB"):format(kb + 0.5)
    end
    -- 색 기준(조정 가능): 150MB 미만 초록 / 300MB 미만 노랑 / 그 이상 빨강
    local function MemLevel(kb)
        local mb = (tonumber(kb) or 0) / 1024
        return (mb < 150 and 0) or (mb < 300 and 1) or 2
    end

    local function AddonCount()
        if C_AddOns and C_AddOns.GetNumAddOns then return C_AddOns.GetNumAddOns() or 0 end
        return (GetNumAddOns and GetNumAddOns()) or 0
    end
    local function AddonInfoAt(i)
        if C_AddOns and C_AddOns.GetAddOnInfo then
            local a, b = C_AddOns.GetAddOnInfo(i)
            if type(a) == "table" then return a.name, a.title end
            return a, b
        end
        if GetAddOnInfo then return GetAddOnInfo(i) end
    end

    -- 돌려주는 값: 목록(애드온별 사용량, 많은 순) 또는 nil(이 클라이언트에서 못 읽을 때), 총량(KB)
    local function CollectMem(wantList)
        local upd = UpdateAddOnMemoryUsage or (C_AddOns and C_AddOns.UpdateAddOnMemoryUsage)
        local get = GetAddOnMemoryUsage or (C_AddOns and C_AddOns.GetAddOnMemoryUsage)
        if not (upd and get) then
            return nil, collectgarbage("count")
        end
        pcall(upd)
        local list, total = wantList and {} or nil, 0
        for i = 1, AddonCount() do
            local okm, kb = pcall(get, i)
            if okm and type(kb) == "number" and not Secret(kb) then
                total = total + kb
                if wantList and kb > 0 then
                    local name, title = AddonInfoAt(i)
                    list[#list + 1] = { name = name or "?", title = (title and title ~= "") and title or name or "?", kb = kb }
                end
            end
        end
        if wantList then table.sort(list, function(a, b) return a.kb > b.kb end) end
        return list or true, total
    end

    local function UpdateMemText()
        if not memFrame then return end
        local list, total = CollectMem(false) -- 5초마다 도는 갱신: 목록·정렬 없이 총량만 계산
        local txt = (list and "애드온 메모리 : " or "UI 메모리 : ") .. PerfColorize(FmtMem(total), MemLevel(total))
        if memFrame.lastTxt ~= txt then
            memFrame.lastTxt = txt
            memFrame.text:SetText(txt)
            FitInfoFrame(memFrame)
        end
    end

    local function ShowMemTooltip(owner)
        local list, total = CollectMem(true)
        GameTooltip:SetOwner(owner, "ANCHOR_BOTTOM")
        GameTooltip:ClearLines()
        GameTooltip:AddDoubleLine(list and "애드온 메모리" or "UI 메모리", FmtMem(total), 1, 0.82, 0, 1, 1, 1)
        if list then
            local n = math.min(#list, DBR().memTopN or 15)
            for i = 1, n do
                local e = list[i]
                -- 개별 애드온 색: 5MB 미만 흰색 / 20MB 미만 노랑 / 그 이상 빨강
                local cr, cg, cb = 1, 1, 1
                if e.kb >= 20480 then cr, cg, cb = 1, 0.35, 0.35 elseif e.kb >= 5120 then cr, cg, cb = 1, 0.9, 0.3 end
                GameTooltip:AddDoubleLine(e.title, FmtMem(e.kb), 1, 1, 1, cr, cg, cb)
            end
            if #list > n then
                GameTooltip:AddLine(("... 외 %d개"):format(#list - n), 0.7, 0.7, 0.7)
            end
        else
            GameTooltip:AddLine("이 클라이언트에서는 애드온별 사용량을 읽을 수 없어 UI 전체 메모리만 표시합니다", 0.7, 0.7, 0.7, true)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("클릭: 메모리 정리 / Shift+드래그: 위치 이동", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end

    function SGSX.MemGC()
        if not collectgarbage then return end
        local okB, before = pcall(collectgarbage, "count")
        pcall(collectgarbage, "collect")
        local okA, after = pcall(collectgarbage, "count")
        if okB and okA then
            Msg(("메모리 정리: %s → %s (%s 줄어듦)"):format(FmtMem(before), FmtMem(after), FmtMem(math.max(0, before - after))))
        end
        UpdateMemText()
    end

    function SGSX.MemApply()
        if DBR().memEnabled == true then
            if not memFrame then
                memFrame = CreateInfoFrame("HanbamMemFrame", "memPos")
                memFrame:SetScript("OnEnter", function(self)
                    ShowMemTooltip(self)
                    self.tipAcc = 0
                    self:SetScript("OnUpdate", function(s, el)       -- 올려둔 동안 1초마다 갱신
                        s.tipAcc = (s.tipAcc or 0) + el
                        if s.tipAcc >= 1 then s.tipAcc = 0; ShowMemTooltip(s) end
                    end)
                end)
                memFrame:SetScript("OnLeave", function(self)
                    self:SetScript("OnUpdate", nil)
                    GameTooltip:Hide()
                end)
                memFrame:SetScript("OnMouseUp", function(_, btn)
                    if btn == "LeftButton" and not IsShiftKeyDown() then SGSX.MemGC() end
                end)
            end
            PlaceInfoFrame(memFrame, "memPos", -54)
            memFrame:Show()
            UpdateMemText()
            if not memTicker then memTicker = C_Timer.NewTicker(5, UpdateMemText) end   -- 5초마다 갱신
        else
            if memFrame then memFrame:Hide() end
            if memTicker then memTicker:Cancel(); memTicker = nil end
        end
    end

    ---------------------------------------------------------------- 슬래시 명령 (/hb range, /hb mem)
    local prevSlash = SGSX.Slash
    function SGSX.Slash(cmd, arg)
        local db = DBR()
        if cmd == "range" or cmd == "거리" then
            local a = (arg or ""):lower()
            if a == "lock" or a == "고정" then
                db.rangeLocked = true; SGSX.RangeApply(); Msg("거리 표시 위치를 고정했습니다.")
            elseif a == "unlock" or a == "해제" then
                db.rangeLocked = false; db.rangeEnabled = true; SGSX.RangeApply()
                Msg("고정을 풀었습니다. 거리 표시를 드래그로 옮긴 뒤 /hb range lock 으로 고정하세요.")
            end
            return true
        end
        return prevSlash and prevSlash(cmd, arg) or false
    end
end)
if not rangeOK then
    print("|cffff0000[한밤나는한방]|r 거리/메모리 표시 생성 실패: " .. tostring(rangeErr))
end
end

-- ===== 설정 창 (직접 그린 창: 왼쪽 분류 / 오른쪽 설정) =====
-- 게임 기본 설정 목록의 한밤나는한방 에는 설명과 "설정 열기" 버튼만 두고, 실제 설정은 이 창에서 바꿈.
-- 열기: /hb options (또는 /hb config, /hb 설정). 값은 바꾸는 즉시 적용/저장됨.
local OpenSettings, ToggleSettings
local realOpenSettings, realToggleSettings
-- 설정창은 처음 열 때만 만듦 (안 열면 메모리를 쓰지 않음)
local function BuildSettingsUI()
    local fontPath = select(1, GameFontNormal:GetFont())
    local GOLD = { 1, 0.82, 0.30 }
    local TEXT = { 0.93, 0.93, 0.93 }
    local SUB  = { 0.62, 0.63, 0.67 }
    local ON   = { 0.35, 0.78, 0.42 }
    local WIN_W, WIN_H, SIDE_W, TOP_H = 860, 640, 196, 52
    local CW = WIN_W - SIDE_W - 40
    local VIEW_H = WIN_H - TOP_H - 20
    local refreshing = false
    local function DB() return SpecGearSwapDB end
    local function I(name) return "Interface\\Icons\\" .. name end

    ---------------------------------------------------------------- 그리기 도우미
    local function Rect(p, layer, r, g, b, a)
        local t = p:CreateTexture(nil, layer)
        t:SetColorTexture(r, g, b, a or 1)
        return t
    end
    local function Text(p, size, color, outline)
        local f = p:CreateFontString(nil, "OVERLAY")
        f:SetFont(fontPath, size, outline and "OUTLINE" or "")
        f:SetTextColor(color[1], color[2], color[3])
        f:SetJustifyH("LEFT")
        return f
    end
    local function Icon(p, size, path)
        local edge = Rect(p, "BORDER", 0, 0, 0, 1)
        edge:SetSize(size + 2, size + 2)
        local t = p:CreateTexture(nil, "ARTWORK")
        t:SetSize(size, size)
        t:SetPoint("CENTER", edge, "CENTER", 0, 0)
        t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        if path then t:SetTexture(path) end
        return t, edge
    end
    local function Button(p, label, w, onClick)
        local b = CreateFrame("Button", nil, p)
        b:SetSize(w, 26)
        Rect(b, "BACKGROUND", 0.24, 0.20, 0.13, 1):SetAllPoints()
        Rect(b, "HIGHLIGHT", GOLD[1], GOLD[2], GOLD[3], 0.18):SetAllPoints()
        local line = Rect(b, "ARTWORK", GOLD[1], GOLD[2], GOLD[3], 0.6)
        line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT"); line:SetHeight(1)
        b.fs = Text(b, 12, TEXT)
        b.fs:SetPoint("CENTER", 0, 0)
        b.fs:SetJustifyH("CENTER")
        b.fs:SetText(label)
        b:SetScript("OnClick", onClick)
        return b
    end
    local function Tooltip(f, title, body)
        f:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(title, 1, 0.82, 0.3)
            if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
            GameTooltip:Show()
        end)
        f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local function PickColor(get, set, redraw)
        local r, g, b = get()
        local function apply()
            set(ColorPickerFrame:GetColorRGB()); redraw()
        end
        local function cancel() set(r, g, b); redraw() end
        if not ColorPickerFrame.hbHooked then
            ColorPickerFrame.hbHooked = true
            ColorPickerFrame:HookScript("OnHide", function(self) self:SetFrameStrata("DIALOG") end)
        end
        ColorPickerFrame:SetFrameStrata("FULLSCREEN_DIALOG")
        if ColorPickerFrame.SetupColorPickerAndShow then
            ColorPickerFrame:SetupColorPickerAndShow({ r = r, g = g, b = b, hasOpacity = false, swatchFunc = apply, cancelFunc = cancel })
        else
            ColorPickerFrame.func = apply; ColorPickerFrame.cancelFunc = cancel; ColorPickerFrame.hasOpacity = false
            ColorPickerFrame:SetColorRGB(r, g, b); ColorPickerFrame:Hide(); ColorPickerFrame:Show()
        end
        ColorPickerFrame:Raise()
    end

    ---------------------------------------------------------------- 창
    local win = CreateFrame("Frame", "HanbamSettings", UIParent)
    win:SetSize(WIN_W, WIN_H)
    win:SetPoint("CENTER", UIParent, "CENTER", 0, 10)
    win:SetFrameStrata("FULLSCREEN_DIALOG")
    win:SetMovable(true); win:SetClampedToScreen(true); win:EnableMouse(true)
    win:Hide()
    Rect(win, "BACKGROUND", 0.07, 0.065, 0.06, 0.98):SetAllPoints()
    for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local e = Rect(win, "BORDER", GOLD[1], GOLD[2], GOLD[3], 0.5)
        e:SetPoint(side[1]); e:SetPoint(side[2]); e:SetSize(1, 1)
    end
    if UISpecialFrames then table.insert(UISpecialFrames, "HanbamSettings") end

    local bar = CreateFrame("Frame", nil, win)
    bar:SetPoint("TOPLEFT", 1, -1); bar:SetPoint("TOPRIGHT", -1, -1); bar:SetHeight(TOP_H)
    bar:EnableMouse(true); bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() win:StartMoving() end)
    bar:SetScript("OnDragStop", function() win:StopMovingOrSizing() end)
    Rect(bar, "BACKGROUND", 0.13, 0.11, 0.08, 1):SetAllPoints()
    local _, logoEdge = Icon(bar, 34, I("Spell_Nature_Regeneration"))
    logoEdge:SetPoint("LEFT", 12, 0)
    local title = Text(bar, 18, GOLD, true)
    title:SetPoint("LEFT", 58, 8); title:SetText("한밤나는한방")
    local version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("HanbamNaneunHanbang", "Version")) or "?"
    local sub = Text(bar, 11, SUB)
    sub:SetPoint("LEFT", 58, -11); sub:SetText("제작 야드  ·  v" .. version .. "  ·  바꾸면 바로 저장돼요")
    local close = Button(bar, "X", 30, function() win:Hide() end)
    close:SetPoint("RIGHT", -10, 0)

    ---------------------------------------------------------------- 항목 만들기용 짧은 함수
    local function Feature(id, icon, name, desc, get, set, children, extra)
        local it = { kind = "feature", id = id, icon = I(icon), name = name, desc = desc, get = get, set = set, children = children }
        for k, v in pairs(extra or {}) do it[k] = v end
        return it
    end
    local function Slider(id, name, lo, hi, step, fmt, get, set)
        return { kind = "slider", id = id, name = name, lo = lo, hi = hi, step = step, fmt = fmt, get = get, set = set }
    end
    local function Check(id, name, get, set, icon) return { kind = "check", id = id, name = name, get = get, set = set, icon = icon } end
    local function Buttons(id, name, list) return { kind = "buttons", id = id, name = name, list = list } end
    local function Note(id, text) return { kind = "note", id = id, name = text } end
    -- SpecGearSwapDB 값 하나를 켜고 끄는 get/set (def = 저장값이 없을 때)
    local function Flag(key, def, after)
        return function() local v = DB()[key]; if v == nil then return def end return v == true end,
            function(v) DB()[key] = v; if after then after(v) end end
    end
    -- 하위 테이블(DB()[tbl][key]) 버전
    local function Sub(tbl, key, def, after)
        return function() local t = DB()[tbl]; if not t or t[key] == nil then return def end return t[key] end,
            function(v) DB()[tbl] = DB()[tbl] or {}; DB()[tbl][key] = v; if after then after(v) end end
    end
    local function Call(name, ...) if SGSX[name] then return SGSX[name](...) end end
    local function Run(cmd) SlashCmdList["HANBAM"](cmd) end
    local function CloseThen(fn) return function() win:Hide(); fn() end end
    local function ResetPos(key, apply) return function() DB()[key] = nil; apply() end end

    ---------------------------------------------------------------- 1. 내 캐릭터
    local specCache = {}
    local function SpecItems()
        local list, cur, db = {}, GetSpecialization(), GetDB()
        for i = 1, (GetNumSpecializations() or 0) do
            local specID, name, _, icon = GetSpecializationInfo(i)
            local info = db[i]
            local key = "spec" .. i .. (i == cur and "cur" or "")
            local it = specCache[key]
            if not it then
                it = { kind = "spec", id = key, spec = i, current = (i == cur) }
                specCache[key] = it
            end
            it.name = (name or ("스펙 " .. i)) .. (i == cur and "  |cff59c76b● 지금 스펙|r" or "")
            -- 전문화 아이콘 (영웅특성 아이콘은 쓰지 않음). 영웅특성 이름은 아래 설명줄에 그대로 표시
            it.icon = icon or (SGSX.SPEC_ICON_PATHS or {})[specID]
            it.isHero = false
            it.desc = info and ("장비: " .. (info.gear or "-") .. "   특성: " .. (info.talentName or "-")
                .. (info.heroName and ("   영웅특성: " .. info.heroName) or "")) or "아직 등록하지 않았어요"
            list[#list + 1] = it
        end
        return list
    end
    local function LoadoutItems()
        local g, s = Flag("ctxLoadoutEnabled", false)
        local ga, sa = Flag("ctxLoadoutAuto", false)
        local kids = { Check("ctxAuto", "묻지 않고 바로 바꾸기", ga, sa),
            Note("ctxNote", "원하는 특성 세트로 바꾼 뒤 [지정]을 누르세요. 스펙마다 따로 저장됩니다.") }
        for _, ctx in ipairs(SGSX.CTX_ORDER or {}) do
            kids[#kids + 1] = Buttons("ctx_" .. ctx, function()
                local specID = SGSX.CurrentLoadout()
                local e = specID and SGSX.GetAssigned(specID, ctx)
                return SGSX.CTX_NAMES[ctx] .. " :  " .. (e and ("|cffffd100" .. (e.name or "?") .. "|r") or "|cff888888지정 안 됨|r")
            end, { { "지정", function() SGSX.AssignLoadout(ctx) end }, { "해제", function() SGSX.ClearLoadout(ctx) end } })
        end
        return Feature("ctxLoadout", "INV_Misc_Book_09", "입장할 때 특성 세트 바꾸기", "쐐기 · 레이드 · PvP에 맞는 특성 세트로 바꿀지 물어봐요", g, s, kids)
    end

    local g1, s1 = Flag("popupTextEnabled", true)
    local g2, s2 = Flag("roleSuggestEnabled", true)
    local mine = {
        { title = "내 스펙 등록 현황", items = SpecItems },
        { title = "자동 전환", items = {
            Feature("switch", "INV_Misc_Gear_01", "장비 · 특성 자동 교체", "스펙을 바꾸면 등록한 장비와 특성을 입혀 줘요", nil, nil, {
                Slider("applyDelay", "스펙 변경 후 대기시간", 0, 10, 0.1, "%.1f초",
                    function() return DB().applyDelay or 5.3 end, function(v) DB().applyDelay = v end),
            }),
            Feature("popupText", "INV_Misc_Note_06", "전환 알림 문구", "바뀐 스펙 · 장비 · 특성을 화면 가운데에 띄워요", g1, s1, {
                Slider("popupDuration", "문구 유지 시간", 1, 8, 0.5, "%.1f초",
                    function() return DB().popupDuration or 3.5 end, function(v) DB().popupDuration = v; hold:SetDuration(v) end),
                Buttons("popupTest", "모양 확인", { { "미리보기", function() Run("test") end } }),
            }),
            Feature("roleSuggest", "Ability_Warrior_DefensiveStance", "역할에 맞는 스펙 제안", "던전 · 레이드에서 역할이 다르면 바꿀지 물어봐요", g2, s2),
            LoadoutItems(),
        } },
    }

    ---------------------------------------------------------------- 2. 파티 · 던전
    local function SoundRow(id, key, def, test)
        local function cycle(d)
            local n = #SGSX.FULL_SOUNDS
            DB()[key] = ((DB()[key] or def) - 1 + d) % n + 1
            SGSX[test]()
        end
        return Buttons(id, function()
            local e = SGSX.FULL_SOUNDS[DB()[key] or def] or SGSX.FULL_SOUNDS[1]
            return "알림 소리 :  |cffffd100" .. e[1] .. "|r"
        end, { { "◀ 이전", function() cycle(-1) end }, { "다음 ▶", function() cycle(1) end } })
    end
    local function TpKids()
        local kids = {}
        for _, d in ipairs({ { "tpSizeHead", "단수 글자 크기", 10, 50, 22 }, { "tpSizeName", "던전 이름 글자 크기", 10, 60, 28 },
            { "tpSizeLoc", "목적지 글자 크기", 8, 40, 15 }, { "tpSizeIcon", "던전 아이콘 크기", 24, 120, 60 } }) do
            kids[#kids + 1] = Slider(d[1], d[2], d[3], d[4], 1, "%d",
                function() return SGSX.DB()[d[1]] or d[5] end, function(v) SGSX.DB()[d[1]] = v; SGSX.TpRefreshLook(true) end)
        end
        kids[#kids + 1] = { kind = "colors", id = "tpColors", name = "글자 색",
            list = { { "head", "단수" }, { "name", "던전 이름" }, { "loc", "목적지" } },
            get = function(k) return SGSX.TpGetColor(k) end, set = function(k, ...) SGSX.TpSetColor(k, ...) end }
        kids[#kids + 1] = Buttons("tpBtns", "위치: Shift+드래그", { { "미리보기", function() SGSX.TpPreview() end },
            { "위치 초기화", function() SGSX.TpResetPos() end }, { "주문 목록", function() Run("tplist") end } })
        return kids
    end
    local party = {
        { title = "파티 알림", items = {
            Feature("paJoin", "INV_Misc_GroupNeedMore", "파티원 가입 알림", "내 파티에 누가 들어오면 알려줘요", Flag("paJoin", true)),
            Feature("paFull", "INV_Misc_GroupLooking", "풀파티 알림", "5명이 다 차면 화면 위에 크게 띄워요", Flag("paFull", true)),
            Feature("paApplicant", "INV_Letter_15", "새 신청자 알림", "내가 만든 파티에 신청이 오면 알려줘요", Flag("paApplicant", true)),
            Feature("paSound", "INV_Misc_Bell_01", "알림 소리", "파티 · 블러드 알림에 소리를 내요", Flag("paSound", true)),
        } },
        { title = "파티 편의", items = {
            Feature("leaderMark", "INV_Crown_01", "파티장 왕관 표시", "기본 파티 · 공격대 창의 파티장에게 왕관을 붙여요",
                Flag("leaderMark", true, function() Call("LeaderMarkApply") end)),
            Feature("insSummary", "INV_Misc_Note_01", "파티 구성 요약", "파티원의 직업 · 전문화 · 템렙을 카드로 보여줘요", Flag("insSummary", true)),
            Feature("browser", "INV_Misc_Spyglass_03", "파티 목록 보기 버튼", "던전 창에 모집 중인 파티를 모아 보는 버튼을 붙여요", Flag("browserEnabled", true)),
        } },
        { title = "쐐기 · 구렁", items = {
            Feature("tpEnabled", "Spell_Arcane_Blink", "순간이동 팝업", "파티에 가입하면 던전 순간이동 버튼을 띄워요", Flag("tpEnabled", true)),
            Feature("mplusIcon", "INV_Misc_Key_03", "신화+ 창에 단수 · 점수", "던전 아이콘에 이름, 최고 단수, 점수를 표시해요",
                Flag("mplusIconInfoEnabled", true, function() Call("MplusIconApply") end)),
            Feature("mplusPct", "INV_Misc_Horn_01", "부족한 몹 % 파티 알림", "최종 보스 후 몹이 100% 미만이면 알려요", Flag("mplusPctAnnounce", true)),
            Feature("delveItems", "INV_Misc_Bag_08", "구렁 아이템 버튼", "은혜 · 봉화를 구렁 안에서 바로 쓰는 버튼", Flag("delveItems", true, function() Call("DelveItemsApply") end)),
        } },
    }
    -- 상세 설정 연결
    party[1].items[2].children = {
        SoundRow("fullSound", "paFullSound", 1, "TestFull"),
        { kind = "input", id = "fullText", name = "알림 문구 (엔터: 미리보기)",
          get = function() return DB().paFullText or "풀파티" end, set = function(v) DB().paFullText = v end,
          enter = function() SGSX.TestFull() end },
    }
    party[1].items[3].children = { SoundRow("appSound", "paApplicantSound", 4, "TestApplicant") }
    party[2].items[2].children = { Buttons("partyCard", "Shift 없이 드래그로 이동", { { "미리보기", CloseThen(function() SGSX.PartyCardPreview() end) },
        { "위치 초기화", function() SGSX.DB().partyCardPos = nil; if HanbamPartyCard then HanbamPartyCard:ClearAllPoints(); HanbamPartyCard:SetPoint("LEFT", UIParent, "LEFT", 40, 80) end end } }) }
    party[3].items[1].children = TpKids()
    party[3].items[4].children = { Buttons("delveTest", "구렁 밖에서 확인", { { "모양 보기", function() SGSX.Slash("delveitem", "test") end } }) }

    ---------------------------------------------------------------- 3. 전투 도우미
    local rcaps, dcaps = SGSX.ResCaps or {}, SGSX.DispelCaps or {}
    local function CSDB() DB().cs = DB().cs or {}; return DB().cs end
    local function CSApply() Call("CSApply") end
    local function CSFlag(key)
        return function() return CSDB()[key] ~= false end, function(v) CSDB()[key] = v; CSApply() end
    end
    local function SpellInput(which, label)
        return { kind = "input", id = "dispel_" .. which, name = label .. " (스킬 이름 입력 후 엔터)",
            get = function() return (DB().dispel and DB().dispel[which]) or "" end,
            enterSet = function(v) Call("DispelSetSpell", which, v) end }
    end
    local csKids = {
        Check("csLocked", "위치 고정 (끄면 Shift+드래그 이동)", CSFlag("locked")),
        Check("csCombatHide", "전투 중 안 쓰는 항목 숨기기", CSFlag("combatHide")),
        Check("csGlow", "전문기술 스킬이 준비되면 반짝이기", CSFlag("glow")),
        Slider("csSize", "아이콘 크기", 24, 64, 2, "%d", function() return CSDB().size or 36 end, function(v) CSDB().size = v; CSApply() end),
        Slider("csMinQ", "보여줄 최저 제작 등급", 1, 3, 1, "%d", function() return CSDB().minQ or 1 end, function(v) CSDB().minQ = v; CSApply() end),
        Note("csCatNote", "|cffffd100표시할 종류|r"),
    }
    for _, c in ipairs({ { "trinket", "장신구 (사용 효과)" }, { "racial", "종족 특성" }, { "profession", "전문기술 스킬" },
        { "healthstone", "생명석" }, { "potion", "물약" }, { "flask", "영약" }, { "food", "물 · 음식" } }) do
        csKids[#csKids + 1] = Check("csCat_" .. c[1], c[2], Sub("cs", "cats_" .. c[1], true))
        local it = csKids[#csKids]
        it.get = function() local t = CSDB().cats or {}; return t[c[1]] ~= false end
        it.set = function(v) CSDB().cats = CSDB().cats or {}; CSDB().cats[c[1]] = v; CSApply() end
    end
    csKids[#csKids + 1] = Note("csExpNote", "|cffffd100물약 · 영약 확장팩|r")
    for _, e in ipairs({ { 11, "한밤" }, { 10, "내부 전쟁" }, { 0, "그 이전" } }) do
        csKids[#csKids + 1] = Check("csExpac" .. e[1], e[2],
            function() local t = CSDB().expac or {}; if t[e[1]] ~= nil then return t[e[1]] end return e[1] == 11 end,
            function(v) CSDB().expac = CSDB().expac or {}; CSDB().expac[e[1]] = v; CSApply() end)
    end
    local csCache = {}
    local function CSItems()
        local list = { Note("csPickNote", "|cffffd100가방에 있는 소모품 중 표시할 것|r") }
        for _, g in ipairs((SGSX.CSList and SGSX.CSList()) or {}) do
            local it = csCache[g.key] or Check("csItem_" .. tostring(g.key), g.name,
                function() return not (CSDB().hidden or {})[g.key] end,
                function(v) CSDB().hidden = CSDB().hidden or {}; CSDB().hidden[g.key] = (not v) or nil; CSApply() end, g.icon)
            csCache[g.key] = it
            list[#list + 1] = it
        end
        return list
    end

    local combat = {
        { title = "부활 · 해제", items = {
            Feature("bres", "Spell_Nature_Reincarnation", "전투 부활 아이콘", "죽은 파티원 아이콘을 눌러 바로 살려요",
                function() return Sub("bres", "enabled", true)() ~= false end, select(2, Sub("bres", "enabled", true)), {
                    Buttons("bresBtns", "위치: Shift+드래그", { { "위치 확인", CloseThen(function() SGSX.BresPreview(true) end) },
                        { "위치 초기화", function() SGSX.BresResetPos() end } }),
                }, { na = not rcaps.battle }),
            Feature("resNormal", "Spell_Holy_Resurrection", "일반 · 단체 부활 아이콘", "전투 밖에서 죽은 파티원을 눌러 살려요",
                Sub("bres", "normalEnabled", true), select(2, Sub("bres", "normalEnabled", true)), nil, { na = not rcaps.normal }),
            Feature("dispel", "Spell_Holy_DispelMagic", "해제 아이콘 (실험판)", "풀 수 있는 디버프가 걸리면 아이콘으로 알려줘요",
                Sub("dispel", "enabled", true), select(2, Sub("dispel", "enabled", true)), {
                    Check("dispelCombat", "전투 중 클릭 해제", Sub("dispel", "combatClick", true, function() Call("DispelApply") end)),
                    Check("dispelVertical", "세로로 배치", Sub("dispel", "vertical", false)),
                    Check("dispelClassColor", "닉네임에 직업 색 쓰기", Sub("dispel", "classColor", true)),
                    Check("dispelAll", "모든 디버프에 알림 (시험용)", Sub("dispel", "showAll", false)),
                    Slider("dispelIcon", "아이콘 크기", 20, 64, 4, "%d", function() return (DB().dispel and DB().dispel.icon) or 40 end,
                        function(v) DB().dispel = DB().dispel or {}; DB().dispel.icon = v; Call("DispelPlace") end),
                    SpellInput("right", "우클릭 스킬"), SpellInput("middle", "휠클릭 스킬"),
                    Buttons("dispelBtns", "위치: Shift+드래그", { { "테스트 모드", CloseThen(function() SGSX.DispelPreview(true) end) },
                        { "위치 초기화", function() SGSX.DispelResetPos() end }, { "전체 초기화", function() SGSX.DispelResetAll() end } }),
                }, { na = not dcaps.dispel }),
            Feature("dispelMove", "Spell_Holy_SealOfValor", "자축 · 범의 욕망 알림 (실험판)", "속박 · 감속이 걸리면 알려줘요 (공포 · 기절은 제외)",
                Sub("dispel", "moveEnabled", true), select(2, Sub("dispel", "moveEnabled", true)), nil, { na = not dcaps.move }),
        } },
        { title = "블러드", items = {
            Feature("lustBar", "Spell_Nature_Bloodlust", "블러드 지속시간 바", "블러드 남은 시간을 막대로 보여줘요",
                Flag("lustBar", true, function() Call("ApplyLustState") end)),
            Feature("lustReady", "Spell_Nature_TimeStop", "블러드 재사용 알림", "다시 쓸 수 있게 되면 알려줘요",
                Flag("lustReady", true, function() Call("ApplyLustState") end)),
        } },
        { title = "거리 · 소모품", items = {
            Feature("range", "Ability_Marksmanship", "대상 거리 표시", "대상까지의 거리를 색깔 숫자로 보여줘요",
                function() return DB().rangeEnabled == true end, function(v) DB().rangeEnabled = v; SGSX.RangeApply() end, {
                    Check("rangeLock", "위치 고정 (끄면 드래그 이동)", Flag("rangeLocked", true, function() SGSX.RangeApply() end)),
                    Check("rangeHostile", "적을 대상으로 잡았을 때만", Flag("rangeHostileOnly", true, function() SGSX.RangeApply() end)),
                    Check("rangeHide", "대상이 없으면 숨기기", Flag("rangeHideNoTarget", false, function() SGSX.RangeApply() end)),
                    Slider("rangeFont", "글자 크기", 12, 80, 1, "%d", function() return DB().rangeFont or 28 end,
                        function(v) DB().rangeFont = v; SGSX.RangeRefreshLook() end),
                    Slider("rangeMargin", "주황색 구간 (공격거리 초과)", 1, 20, 1, "%d미터", function() return DB().rangeMargin or 5 end,
                        function(v) DB().rangeMargin = v; SGSX.RangeRefreshLook() end),
                    { kind = "colors", id = "rangeColors", name = "거리 색",
                      list = { { "near", "공격 가능" }, { "mid", "조금 멀다" }, { "far", "멀다" } },
                      get = function(k) return SGSX.RangeGetColor(k) end, set = function(k, ...) SGSX.RangeSetColor(k, ...) end },
                    Buttons("rangeMode", function()
                        return "공격거리 판별 :  |cffffd100" .. (({ melee = "근접", ranged = "원거리" })[DB().rangeMode] or "자동") .. "|r"
                    end, { { "바꾸기", function()
                        DB().rangeMode = ({ auto = "melee", melee = "ranged", ranged = "auto" })[DB().rangeMode or "auto"]
                        SGSX.RangeRefreshLook()
                    end }, { "위치 초기화", function() SGSX.RangeResetPos() end } }),
                }),
            Feature("csEnabled", "INV_Potion_54", "소모품 슬롯", "물약 · 영약 · 음식 · 장신구를 한 줄에 모아요", CSFlag("enabled")),
        } },
    }
    combat[2].items[1].children = { Buttons("lustTest", "Shift+드래그로 이동", { { "미리보기", function() Run("lust") end } }) }
    combat[2].items[2].children = { Check("lustClassOnly", "블러드 가능 직업일 때만 알림", Flag("lustClassOnly", true)) }
    local csFeature = combat[3].items[2]
    csFeature.children = function()
        local out = {}
        for _, v in ipairs(csKids) do out[#out + 1] = v end
        for _, v in ipairs(CSItems()) do out[#out + 1] = v end
        return out
    end

    ---------------------------------------------------------------- 4. 화면 표시
    local perfGet = function() return DB().perfEnabled == true end
    local screen = {
        { title = "미니맵 · 화면 정보", items = {
            Feature("minimap", "INV_Misc_Map_01", "미니맵 버튼", "좌클릭 빠른 전환 · 우클릭 등록 · Shift+클릭 설정", nil, nil, {
                Slider("btnScale", "버튼 크기", 0.5, 2.5, 0.1, "%.1f배", function() return DB().btnScale or 1 end,
                    function(v) if ApplyMinimapScale then ApplyMinimapScale(v) else DB().btnScale = v end end),
                Check("infoHorizontal", "스펙 정보를 가로로 표시", Flag("infoHorizontal", false, function() if UpdateMinimapDisplay then UpdateMinimapDisplay() end end)),
                Check("miniLock", "버튼 위치 잠금", function() return DB().locked == true end,
                    function(v) if (DB().locked == true) ~= v then Call("ToggleMiniLock") end end),
                Buttons("miniReset", "버튼을 잃어버렸을 때", { { "위치 초기화", ResetPos("btnPoint", function() if ReloadSavedSettings then ReloadSavedSettings() end end) } }),
            }),
            Feature("perf", "INV_Misc_PocketWatch_01", "FPS / 핑 표시", "Shift+드래그로 위치를 옮겨요",
                perfGet, function(v) DB().perfEnabled = v; ApplyPerfSettings() end, {
                    Check("perfTip", "마우스를 올리면 정보창 보기", Flag("perfTooltipEnabled", true)),
                    Note("tipNote", "|cffffd100정보창에 담을 내용|r"),
                    Check("tipVault", "위대한 금고 진행도", Flag("tipVault", true)),
                    Check("tipMplus", "이번 주 쐐기 기록", Flag("tipMplus", true)),
                    Check("tipDaily", "일일 초기화까지 남은 시간", Flag("tipDaily", true)),
                    Check("tipRaid", "레이드 귀속 진행도", Flag("tipRaidProgress", true)),
                    Buttons("perfReset", "표시 위치", { { "위치 초기화", ResetPos("perfPos", ApplyPerfSettings) } }),
                }),
            Feature("guild", "INV_Shirt_GuildTabard_01", "길드원 접속 수", "마우스를 올리면 접속자 목록이 나와요",
                function() return DB().guildEnabled == true end, function(v) DB().guildEnabled = v; ApplyGuildSettings() end, {
                    Check("guildAttach", "FPS / 핑 옆에 붙이기", Flag("guildAttach", false, function() if PlaceGuildFrame then PlaceGuildFrame() end end)),
                    Buttons("guildReset", "표시 위치", { { "위치 초기화", ResetPos("guildPos", function() ApplyGuildSettings(); if PlaceGuildFrame then PlaceGuildFrame() end end) } }),
                }),
            Feature("mem", "INV_Gizmo_02", "애드온 메모리 표시", "클릭하면 메모리를 정리해요",
                function() return DB().memEnabled == true end, function(v) DB().memEnabled = v; SGSX.MemApply() end, {
                    Slider("memTopN", "툴팁에 보여줄 애드온 수", 5, 30, 1, "%d개", function() return DB().memTopN or 15 end, function(v) DB().memTopN = v end),
                }),
        } },
    }

    ---------------------------------------------------------------- 5. 재화 · 정보
    local function RefreshSeason() if RefreshSeasonPanel then RefreshSeasonPanel() end end
    local seasonCache = {}
    local function ResourceItems()
        local list, ids = {}, {}
        for _, id in ipairs(seasonTop or {}) do ids[#ids + 1] = id end
        for _, id in ipairs(seasonGrid or {}) do ids[#ids + 1] = id end
        for _, id in ipairs(ids) do
            local it = seasonCache[id]
            if not it then
                local name, icon
                if id < 0 then
                    name, icon = GetItemInfo(-id) or "금고 열쇠 파편", GetItemIcon and GetItemIcon(-id)
                else
                    local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, id)
                    if ok and info then name, icon = info.name, info.iconFileID end
                end
                it = Check("res" .. id, name or tostring(id),
                    function() return not (DB().seasonHidden or {})[id] end,
                    function(v) DB().seasonHidden = DB().seasonHidden or {}; DB().seasonHidden[id] = (not v) or nil; RefreshSeason() end, icon)
                seasonCache[id] = it
            end
            list[#list + 1] = it
        end
        if #list == 0 then list[1] = Note("resEmpty", "시즌 자원 패널을 켜고 캐릭터창(C)을 한 번 열면 목록이 채워져요.") end
        return list
    end
    local function SizeSet(v)
        DB().seasonFontSize = DB().seasonFontSize or {}; DB().seasonFontSize.midnight = v
        if activeSeasonView == "midnight" then RefreshSeason() end
    end
    local function SC(id, name, key) return Check(id, name, Flag(key, true, RefreshSeason)) end
    local info = {
        { title = "시즌 자원 (캐릭터창 옆)", items = {
            Feature("season", "INV_Misc_Coin_01", "시즌 자원 패널", "문장 · 열쇠 등을 캐릭터창 옆에 모아 보여줘요",
                function() return DB().seasonEnabled == true end, function(v) DB().seasonEnabled = v; ApplySeasonSettings() end, {
                    Check("midnightView", "한밤 1시즌 탭 표시", function() local t = DB().seasonViewEnabled or {}; return t.midnight ~= false end,
                        function(v) DB().seasonViewEnabled = DB().seasonViewEnabled or {}; DB().seasonViewEnabled.midnight = v; ApplySeasonSettings() end),
                    Slider("seasonFont", "글자 크기", 10, 24, 1, "%d", function() return (DB().seasonFontSize or {}).midnight or 14 end, SizeSet),
                    Slider("seasonAlpha", "패널 투명도", 0.2, 1, 0.05, "%.2f", function() return DB().seasonAlpha or 1 end,
                        function(v) DB().seasonAlpha = v; RefreshSeason() end),
                    SC("seasonWeekly", "주간 획득량 표시", "seasonWeekly"), SC("seasonNames", "자원 이름 표시", "seasonNames"),
                    SC("seasonShort", "자원 이름 줄여 쓰기", "seasonShort"), SC("seasonDelves", "풍요로운 구덩이 표시", "seasonDelves"),
                    SC("seasonWeeklyColor", "주간 한도를 채우면 초록색", "seasonWeeklyColor"),
                    Buttons("seasonAnchor", "붙일 위치", { { "캐릭터창", function() Run("seasonframe character") end },
                        { "화면 고정", function() Run("seasonframe free") end },
                        { "위치 초기화", ResetPos("seasonPos", function() SpecGearSwapDB.seasonFree = nil; ApplySeasonSettings() end) } }),
                    { kind = "input", id = "seasonAdd", name = "목록에 없는 재화 추가 (이름 입력 후 엔터)",
                      get = function() return "" end, enterSet = function(v) if v ~= "" then Run("season add " .. v) end end },
                    Buttons("seasonList", "추가한 재화", { { "목록 보기", function() Run("season list") end },
                        { "기본값으로", function() Run("season reset") end } }),
                }),
            Feature("resources", "INV_Misc_Coin_02", "표시할 재화 고르기", "패널에 보여줄 재화를 아이콘으로 골라요", nil, nil, ResourceItems),
        } },
        { title = "아이템 · 툴팁", items = {
            Feature("bagIlvl", "INV_Misc_Bag_08", "가방 아이템 레벨", "가방 속 무기 · 방어구에 아이템 레벨을 표시해요", Flag("bagIlvl", true, function() Call("BagIlvlApply") end)),
            Feature("ttExpac", "INV_Misc_Book_09", "확장팩 표시", "어느 확장팩 아이템인지 알려줘요", Flag("ttExpac", true)),
            Feature("ttSource", "INV_Misc_Map_01", "던전 장비 획득처", "어느 던전 · 보스에서 나오는지 알려줘요", Flag("ttSource", true)),
            Feature("ttMat", "INV_Fabric_Silk_01", "재료 용도", "이 재료가 어떤 제작에 쓰이는지 알려줘요", Flag("ttMat", true)),
            Feature("ttPrice", "INV_Misc_Coin_02", "경매장 시세", "시세 · 변동 · 시세차익을 보여줘요", Flag("ttPrice", true), nil, {
                Check("ttAhAuto", "경매장을 열 때 가격 자동 저장", Flag("ttAhAuto", true)),
                Buttons("ahBtns", "가격 데이터", { { "지금 저장", function() Run("ah") end }, { "지우기", function() Run("ahclear") end } }),
            }),
        } },
        { title = "알림", items = {
            Feature("vaultAlert", "INV_Misc_Bag_10", "금고 수령 알림", "받지 않은 금고 보상이 있으면 접속할 때 알려줘요", Flag("vaultAlertEnabled", true)),
        } },
    }
    do local t = info[2].items[4]; t.get, t.set = Flag("ttPrice", true) end

    ---------------------------------------------------------------- 6. 계정 · 도구
    local function Tool(id, icon, name, desc, label, fn)
        return Feature(id, icon, name, desc, nil, nil, nil, { action = { label, fn } })
    end
    local account = {
        { title = "내 모든 캐릭터", items = {
            Feature("acct", "INV_Misc_Book_09", "계정 기록 수집", "골드 · 템렙 · 쐐기 점수 · 가방 물건을 기록해요", Flag("acctEnabled", true)),
            Tool("openChars", "INV_Misc_GroupLooking", "계정 현황판", "전 캐릭터를 표로 한눈에 봐요", "열기", CloseThen(function() SGSX.ShowChars() end)),
            Tool("openKeys", "INV_Misc_Key_03", "쐐기 기록", "점수를 올리기 좋은 던전을 추천해요", "열기", CloseThen(function() SGSX.ShowKeys() end)),
            Tool("openFind", "INV_Misc_Spyglass_03", "아이템 검색", "어느 캐릭터가 가지고 있는지 찾아줘요", "열기", CloseThen(function() SGSX.ShowFind() end)),
        } },
        { title = "채팅 · 문제 해결", items = {
            Feature("chatUrl", "INV_Letter_15", "채팅 웹주소 복사", "채팅의 웹주소를 누르면 복사창이 열려요", Flag("chatUrlEnabled", true)),
            Tool("debug", "INV_Misc_Wrench_01", "문제 진단 정보", "오류 제보할 때 복사해 보내는 창이에요", "열기", CloseThen(function() Run("debug") end)),
        } },
    }

    ---------------------------------------------------------------- 7. 도움말
    local help = {}
    help[#help + 1] = { title = "스펙 · 장비", items = {} }
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide1", "INV_Misc_Note_01", "스펙 전환 자동 적용", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody1", "스펙을 바꾸면 등록해 둔 장비 세트와 특성 세트를 자동으로 적용합니다.\n등록: 원하는 스펙·장비·특성으로 맞춘 뒤 미니맵 버튼 우클릭 (또는 /hb set 장비세트이름).\n스펙을 바꾼 뒤 적용까지 기다리는 시간은 '내 캐릭터'에서 조절합니다.") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide2", "INV_Misc_Note_01", "전환 문구", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody2", "적용되면 화면 중앙에 스펙·장비·특성·영웅특성을 띄웁니다. 표시 여부와 유지 시간은 '내 캐릭터', 미리보기는 '도움말'에 있습니다.") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide3", "INV_Misc_Note_01", "미니맵 버튼", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody3", "좌클릭: 등록된 스펙 빠른 적용  /  Shift+좌클릭: 설정창\n우클릭: 현재 장비를 스펙 이름 세트로 저장하고 등록\nCtrl+클릭: 위치 잠금/해제  /  드래그: 위치 이동") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide4", "INV_Misc_Note_01", "역할에 맞는 스펙 제안", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody4", "던전·레이드에서 맡은 역할이 지금 스펙과 다르면, 맞는 스펙으로 바꿀지 물어봅니다. ('내 캐릭터'에서 끌 수 있음)") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide5", "INV_Misc_Note_01", "상황별 특성 로드아웃", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody5", "쐐기 던전 / 레이드 / PvP에 들어가면 지정해 둔 특성 세트로 바꿀지 물어봅니다 (자동 적용도 선택 가능).\n'내 캐릭터'에서 원하는 특성 세트로 바꾼 뒤 [지정]을 누르세요. 스펙마다 따로 저장됩니다.") }) end
    help[#help + 1] = { title = "파티 · 던전", items = {} }
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide6", "INV_Misc_Note_01", "부활 아이콘", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody6", "파티원이 죽으면 그 사람 이름의 아이콘이 나타나고, 누르면 대상을 안 잡아도 바로 부활시킵니다. 부활하면 아이콘은 저절로 사라집니다.\n● 전투 부활(파랑 테두리): 드루이드·죽음의 기사·성기사·흑마법사. 오른쪽 아래 숫자는 남은 횟수(0이면 빨강), 소용돌이는 쿨타임입니다. 드루이드·성기사는 전투 중에만 이 아이콘이 나옵니다.\n● 일반 부활(초록 테두리): 드루이드·성기사·사제·주술사·수도사·기원사. 전투 밖에서만 나옵니다. 죽은 사람이 2명 이상이고 단체 부활 스킬을 배운 전문화면 아이콘 1개(보라 테두리, 'N명 단체 부활')로 바뀝니다.\n● 쓸 수 있으면(자원 충족 + 횟수 + 스킬 사거리 안) 노란색으로 반짝입니다. 반짝일 때 누르면 즉시 부활합니다. 자원이 모자라거나 횟수가 없으면 어두워지고, 사거리 밖이면 붉게 보입니다.\n처음 위치는 화면 위쪽 가운데이며 Shift+좌클릭 드래그로 옮길 수 있습니다 (전투 중 불가). '전투 도우미'의 [위치 확인 / 이동] 또는 /hb bres 로 죽은 사람이 없어도 미리 옮길 수 있습니다.\n끄려면 '전투 도우미' 또는 /hb bres off. 문제가 있으면 /hb bres debug.") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide7", "INV_Misc_Note_01", "해제 아이콘", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody7", "내가 풀 수 있는 디버프(마법·저주·질병·독)가 걸린 사람 자리에 알림 칸이 나타납니다. 자리는 나, 파티원 1~4 순서로 고정입니다. 풀 수 없는 디버프에는 뜨지 않고, 디버프가 사라지면 칸도 사라집니다.\n● 칸 안: 내 해제 스킬 아이콘(쿨타임이 돌고, 자원이 모자라면 어두워짐), 디버프 종류별 테두리 색(마법 파랑·저주 보라·질병 갈색·독 초록), 디버프 남은 시간, 중첩 수, 닉네임(직업 색).\n● 좌클릭 = 해제 스킬. 우클릭·휠클릭 = 내가 지정한 스킬(예: 자유의 축복). 설정의 입력칸이나 /hb dispel right 스킬이름, /hb dispel middle 스킬이름 으로 지정하고, 비우면 해제됩니다.\n● 이동 방해 알림(성기사 자유의 축복·수도사 범의 욕망): 속박·감속 디버프가 걸리면(공포·기절은 제외) 해제 줄 아래 2번째 줄(주황 테두리)에 알림이 뜨고, 누르면 그 사람에게 씁니다. 기본은 켜짐이며 설정의 스위치나 /hb dispel move off 로 끌 수 있습니다. 서버에 따라 안 뜰 수 있습니다.\n● 가로/세로 배치와 아이콘 크기를 바꿀 수 있고, '테스트 모드'로 디버프가 없어도 모양과 크기를 미리 봅니다. Shift+좌클릭 드래그로 이동 (전투 중 불가).\n디버프를 직접 읽는 방식이라 사설서버에서도 동작합니다. 기본은 켜짐. 안 뜰 때는 /hb dispel all 로 모든 디버프 알림을 켜서 시험해 보고, /hb dispel debug 결과를 알려주세요(디버프를 읽을 수 있는지, 몇 개 보이는지 나옵니다). 설정이 꼬이면 설정창의 '해제 설정 전체 초기화' 또는 /hb dispel resetall.") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide8", "INV_Misc_Note_01", "파티 알림", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody8", "내 파티에 누가 들어오거나 새 신청이 오면 소리로 알려줍니다. 5명이 다 차면 화면 상단에 '풀파티'를 잠깐 띄우고, 문구와 소리는 설정창에서 직접 정할 수 있습니다. (/hb full 로 미리보기, /hb tp 로 순간이동 팝업 미리보기)") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide9", "INV_Misc_Note_01", "쐐기 순간이동 팝업", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody9", "파티찾기로 신청한 파티에 들어가면 쐐기 단수, 던전 이름, 순간이동 아이콘과 목적지를 띄웁니다. 아이콘을 누르면 순간이동합니다. 순간이동 주문이 해금돼 있어야 버튼이 나오고, 전투 중에는 전투가 끝난 뒤에 활성화됩니다. 왼쪽에 던전 아이콘, 오른쪽에 쐐기 단수(+N 신화 쐐기돌)와 던전 이름, 맨 위에 목적지가 나옵니다. 글자별 색·크기는 '파티 · 던전'에서 바꾸고, Shift+좌클릭 드래그로 위치를 옮깁니다. (/hb tp 던전이름 [단수] 으로 미리보기)") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide10", "INV_Misc_Note_01", "신화+ 던전 창 · 쐐기 알림", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody10", "신화+ 던전 창의 던전 아이콘 위에 축약 이름과 최고 단수(+18), 아래에 던전별 점수를 보여줍니다.\n최종 보스를 잡았는데 몹이 100% 미만이면 파티 채팅으로 알립니다. 같은 길드원이 3명 이상이면 한글, 아니면 영문이며 /hb pct 로 직접 알릴 수도 있습니다. 모두 '파티 · 던전'에서 설정합니다.") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide11", "INV_Misc_Note_01", "파티 구성 요약", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody11", "5인 파티에서 파티원이 모이면 탱·힐·딜 구성과 평균 템렙, 각자의 전문화와 템렙(내 템렙과의 차이)을 채팅창에 한 번만 정리해서 보여줍니다. 나에게만 보이고, 공격대나 지나가는 사람은 검사하지 않습니다.\n거리가 멀거나 전투 중이면 일부 파티원은 읽지 못할 수 있고, 가까이 오면 다시 읽어서 완성된 목록을 한 번 더 보여줍니다.") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide12", "INV_Misc_Note_01", "파티 리더 표시", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody12", "기본 파티/공격대 프레임에 파티장 왕관 아이콘을 붙입니다. '파티 · 던전'에서 끌 수 있습니다.") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide13", "INV_Misc_Note_01", "구렁 아이템 버튼", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody13", "구렁에 들어가면 가방에 있는 '보물 추적자의 은혜', '희망의 봉화' 사용 버튼을 화면 중앙에 띄웁니다. '파티 · 던전'에서 켜고 끄고, Shift+드래그로 옮깁니다.\n/hb delveitem 으로 구렁으로 인식되는지와 가방에서 찾은 아이템을 확인하고, /hb delveitem test 로 구렁 밖에서도 모양을 볼 수 있습니다.\n주간 정보 패널 제목 줄의 은혜·봉화 표시는 가방 보유, 이번 주 사용, 이번 주 획득 여부를 보여줍니다. (칸을 Shift+클릭하면 사용 여부를 직접 바꿉니다)") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide14", "INV_Misc_Note_01", "블러드 알림 · 지속시간 바", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody14", "블러드가 시작되면 남은 시간을 바로 표시하고, 포만 디버프가 사라지면 '블러드 다시 사용 가능'을 알려줍니다. 한밤은 전투 중 오라 정보를 가릴 수 있어서 이 기능은 근사값입니다. (정확한 값을 못 읽으면 시작 후 40초, 포만 후 10분 기준으로 계산) (/hb lust 로 미리보기)") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide15", "INV_Misc_Note_01", "파티 목록 보기", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody15", "던전 및 공격대 창 오른쪽 위의 '파티 목록 보기' 버튼으로 모집 중인 파티를 한눈에 봅니다. 채팅창에서는 /hb 파티찾기. ('파티 · 던전'에서 끌 수 있음)") }) end
    help[#help + 1] = { title = "화면 표시", items = {} }
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide16", "INV_Misc_Note_01", "FPS / 핑 표시", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody16", "화면에 FPS와 핑(로컬(서버) ms)을 보여줍니다. Shift+드래그로 위치를 옮깁니다.\n마우스를 올리면 서버 시간, 주간·일일 새로고침, 위대한 금고, 이번 주 쐐기 기록, 던전 귀속 정보가 나옵니다. 보일 항목은 '화면 표시'의 FPS / 핑 설정에서 고릅니다.") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide17", "INV_Misc_Note_01", "길드원 접속", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody17", "접속 중인 길드원 수를 보여주고, 마우스를 올리면 접속자 목록이 나옵니다. FPS/핑 옆에 붙이거나 따로 둘 수 있습니다.") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide18", "INV_Misc_Note_01", "대상 거리 표시", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody18", "대상까지의 거리를 숫자로 보여주고, 공격 가능 거리에 따라 색이 바뀝니다. 직업·특성으로 근접/원거리를 자동으로 판별하며, 안 맞으면 '전투 도우미'에서 직접 고릅니다.\nShift+드래그로 위치를 옮기고 /hb range lock 으로 고정합니다. 거리가 이상하면 대상을 잡고 /hb range debug 결과를 확인하세요.") }) end
    help[#help + 1] = { title = "자원 · 주간", items = {} }
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide19", "INV_Misc_Note_01", "시즌 자원 패널", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody19", "캐릭터창 옆에 시즌 자원(문장·열쇠 등)을 보여줍니다. 각 줄에 주간 획득량 (주 n/한도)이 붙고, 주간 한도를 채우면 초록색으로 바뀝니다.\n'재화 · 정보'에서 자원별로 숨기고 글자 크기·투명도를 조절합니다.") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide20", "INV_Misc_Note_01", "소모품 슬롯", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody20", "장신구(사용 효과)·종족 특성·전문기술 스킬·생명석·물약·영약·물/음식 중 가방에 있는 것만 한 줄로 보여주고, 누르면 바로 사용합니다. 같은 종류는 가장 높은 제작 등급 하나만 보입니다.\n전투 중에는 영약·음식·전문기술 스킬을 숨길 수 있고, 위치 고정을 끄면 Shift+드래그로 옮깁니다. 표시할 종류·확장팩·최저 제작 등급과 항목별 표시는 '전투 도우미'에서 고릅니다.") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide21", "INV_Misc_Note_01", "주간 · 일일 새로고침", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody21", "주간 새로고침은 매주 월요일 17:00(KST)까지 남은 시간, 일일 새로고침은 매일 13:00(KST)까지 남은 시간입니다. 게임이 주는 값이 아니라 애드온이 직접 계산한 값입니다.") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide22", "INV_Misc_Note_01", "위대한 금고 · 쐐기 기록 · 레이드 진행도", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody22", "금고는 쐐기/레이드/월드 슬롯별 달성 수(예: 2/3)와 다음 슬롯까지 진행도를 보여줍니다.\n쐐기는 이번 주 완료 횟수와 최고 단수, 귀속 목록에는 처치한 보스 수(예: 3/8 처치)를 붙여 보여줍니다.") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide23", "INV_Misc_Note_01", "금고 수령 알림", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody23", "로그인할 때 받지 않은 금고 보상이 있으면 화면 중앙 문구와 채팅으로 알려줍니다. ('재화 · 정보'에서 끌 수 있음)") }) end
    help[#help + 1] = { title = "계정 · 도구", items = {} }
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide24", "INV_Misc_Note_01", "계정 현황판", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody24", "전 캐릭터의 골드·아이템 레벨·쐐기 점수를 표로 보여줍니다. 캐릭터마다 한 번씩 접속해야 목록에 올라가며, 목록에서 Shift+우클릭하면 그 캐릭터를 뺄 수 있습니다. (/hb chars)") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide25", "INV_Misc_Note_01", "쐐기 기록", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody25", "던전별 최고 단수와 점수를 보여주고, 점수가 가장 낮은 3개 던전을 '추천'으로 표시합니다. (/hb keys)") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide26", "INV_Misc_Note_01", "전 캐릭터 아이템 검색", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody26", "가방은 자동으로, 은행과 전투부대 은행은 각각 한 번 열면 기록됩니다. 이름 일부만 입력해도 찾고, 어느 캐릭터의 가방/은행에 몇 개 있는지 보여줍니다. (/hb find 이름)") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide27", "INV_Misc_Note_01", "아이템 툴팁", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody27", "던전 장비가 어느 던전·보스에서 나오는지, 재료가 어떤 제작에 쓰이는지, 경매장 시세·지난번 대비 변동·시세차익을 툴팁에 추가합니다. 경매장 가격은 경매장을 열 때 자동 저장되며 /hb ah 로 직접 저장할 수도 있습니다. '재화 · 정보'에서 항목별로 끕니다.") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide28", "INV_Misc_Note_01", "채팅 웹주소 복사", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody28", "채팅에 올라온 웹주소를 파란 링크로 바꾸고, 클릭하면 복사창이 열립니다. '계정 · 도구'에서 끌 수 있습니다.") }) end
    help[#help + 1] = { title = "기타", items = {} }
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide29", "INV_Misc_Note_01", "메모리 · 꺼진 기능", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody29", "필요한 기능만 켜서 쓰세요. 꺼 둔 기능은 이벤트·타이머·창을 만들지 않아 CPU와 메모리를 쓰지 않습니다. 설정창도 처음 열 때만 만들어집니다.\n계정 기록 수집, 파티 알림, 순간이동 팝업, 파티 구성 요약, 블러드 알림, 파티 목록 버튼, 역할 제안, 거리·메모리·시즌 자원 표시는 각각 끌 수 있습니다.\n사용량은 '화면 표시'의 '애드온 메모리 표시'로 확인하고, 클릭하면 메모리를 정리합니다. (/hb mem)") }) end
    do local sec = help[#help]; sec.items[#sec.items + 1] = Feature("guide30", "INV_Misc_Note_01", "명령어", "[설정 ▼]을 누르면 설명이 펼쳐져요", nil, nil, { Note("guideBody30", "'도움말'에 전체 명령어가 있습니다. 채팅창에 /hb help 를 입력해도 볼 수 있습니다.") }) end
    help[#help + 1] = { title = "채팅 명령어", items = { Feature("cmds", "INV_Misc_Note_06", "전체 명령어", "채팅창에 입력하는 명령어 목록", nil, nil, { Note("cmdBody", "/hb  :  등록 현황\n/hb set 장비세트이름  :  현재 스펙에 장비+특성 등록\n/hb gear 장비세트이름  :  장비+특성 바로 적용\n/hb list  :  등록 목록 (채팅)\n/hb toggle  :  다음 스펙으로 전환\n/hb test  :  전환 문구 미리보기\n/hb options (또는 /hb 설정)  :  이 설정창\n미니맵 버튼 Shift+좌클릭  :  이 설정창\n/hb seasonframe  :  시즌 자원 붙일 창 지정\n/hb season  :  시즌 자원 목록 관리\n/hb find 이름  :  전 캐릭터 아이템 검색 (Shift+클릭으로 입력)\n/hb chars  :  계정 현황판\n/hb keys  :  쐐기 기록\n/hb loadout set|clear mplus|raid|pvp  :  상황별 특성 지정/해제\n/hb tp 던전이름 [단수]  :  순간이동 팝업 미리보기\n/hb tplist  :  순간이동 주문 목록\n/hb 파티찾기  :  파티 목록 창\n/hb full  :  풀파티 알림 미리보기\n/hb app  :  신청자 알림 미리보기\n/hb lust  :  블러드 바/알림 미리보기\n/hb bres  :  부활 아이콘 위치 확인/이동 (on|off|reset|debug)\n/hb dispel  :  해제 아이콘(실험판) 테스트 모드 (on|off|all|move|reset|resetall|right|middle|debug)\n/hb delveitem  :  구렁 아이템 버튼 진단 (test: 구렁 밖에서 모양 확인)\n/hb help  :  전체 명령어") }) } }

    local CATS = {
        { name = "내 캐릭터",   hint = "스펙 · 장비 · 특성", icon = "INV_Misc_Gear_01", sections = mine },
        { name = "파티 · 던전", hint = "알림 · 쐐기 · 구렁", icon = "INV_Misc_GroupNeedMore", sections = party },
        { name = "전투 도우미", hint = "부활 · 해제 · 거리", icon = "Ability_Marksmanship", sections = combat },
        { name = "화면 표시",   hint = "미니맵 · FPS · 길드", icon = "INV_Misc_PocketWatch_01", sections = screen },
        { name = "재화 · 정보", hint = "시즌 자원 · 툴팁", icon = "INV_Misc_Coin_01", sections = info },
        { name = "계정 · 도구", hint = "현황판 · 검색 · 채팅", icon = "INV_Misc_Spyglass_03", sections = account },
        { name = "도움말",      hint = "사용법 · 명령어", icon = "INV_Misc_QuestionMark", sections = help },
    }

    ---------------------------------------------------------------- 오른쪽 목록 (스크롤)
    local sf = CreateFrame("ScrollFrame", "HanbamSettingsScroll", win)
    sf:SetPoint("TOPLEFT", SIDE_W + 16, -(TOP_H + 10))
    sf:SetSize(CW + 12, VIEW_H)
    local body = CreateFrame("Frame", nil, sf)
    body:SetSize(CW, VIEW_H)
    sf:SetScrollChild(body)
    local thumb = Rect(sf, "OVERLAY", GOLD[1], GOLD[2], GOLD[3], 0.6)
    thumb:SetWidth(4)
    local total = VIEW_H
    local function Scroll(to)
        local maxS = math.max(0, total - VIEW_H)
        to = math.max(0, math.min(maxS, to))
        sf:SetVerticalScroll(to)
        thumb:SetShown(maxS > 0)
        if maxS > 0 then
            local h = math.max(30, VIEW_H * VIEW_H / total)
            thumb:SetHeight(h); thumb:ClearAllPoints()
            thumb:SetPoint("TOPRIGHT", sf, "TOPRIGHT", 0, -(to / maxS) * (VIEW_H - h))
        end
    end
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(_, d) Scroll(sf:GetVerticalScroll() - d * 50) end)

    local selected, query = 1, ""
    local collapsed, expanded, widgets, shown = {}, {}, {}, {}
    local Render
    local function Changed()
        if SGSX.ApplyFeatures then SGSX.ApplyFeatures() end
        Render()
    end

    local function Switch(p)
        local b = CreateFrame("Button", nil, p)
        b:SetSize(74, 24)
        local track = Rect(b, "ARTWORK", 0.3, 0.3, 0.32, 1)
        track:SetSize(40, 18); track:SetPoint("RIGHT", 0, 0)
        local knob = Rect(b, "OVERLAY", 0.96, 0.96, 0.96, 1)
        knob:SetSize(14, 14)
        local label = Text(b, 11, SUB)
        label:SetPoint("RIGHT", track, "LEFT", -6, 0)
        function b:Draw(v)
            if v then track:SetColorTexture(ON[1], ON[2], ON[3], 1) else track:SetColorTexture(0.3, 0.3, 0.32, 1) end
            knob:ClearAllPoints(); knob:SetPoint("LEFT", track, "LEFT", v and 24 or 2, 0)
            label:SetText(v and "켜짐" or "꺼짐")
        end
        return b
    end

    ---------------------------------------------------------------- 종류별 위젯
    local BUILD = {}
    local function Row(h, indent, alpha)
        local f = CreateFrame("Frame", nil, body)
        f:SetSize(CW - indent, h)
        f.h, f.indent = h, indent
        Rect(f, "BACKGROUND", 1, 0.95, 0.85, alpha or 0.035):SetAllPoints()
        return f
    end

    function BUILD.feature(it)
        local f = Row(48, 0, 0.055)
        f:EnableMouse(true)
        local tex, edge = Icon(f, 30, it.icon)
        edge:SetPoint("LEFT", 10, 0)
        local name = Text(f, 14, TEXT)
        name:SetPoint("TOPLEFT", 52, -8)
        local desc = Text(f, 11, SUB)
        desc:SetPoint("TOPLEFT", 52, -28); desc:SetWidth(CW - 250); desc:SetWordWrap(false)
        name:SetText(it.name .. (it.na and "  |cff888888(이 직업은 해당 없음)|r" or ""))
        desc:SetText(it.desc)
        Tooltip(f, it.name, it.desc)
        local sw, more
        if it.get then
            sw = Switch(f); sw:SetPoint("RIGHT", -10, 0)
            sw:SetScript("OnClick", function() it.set(not it.get()); Changed() end)
        elseif it.action then
            local b = Button(f, it.action[1], 74, it.action[2]); b:SetPoint("RIGHT", -10, 0)
        end
        if it.children then
            more = Button(f, "", 72, function() expanded[it.id] = not expanded[it.id]; Render() end)
            more:SetPoint("RIGHT", -94, 0)
        end
        function f.refresh()
            if sw then sw:Draw(it.get()) end
            if more then more.fs:SetText(expanded[it.id] and "접기 ▲" or "설정 ▼") end
            tex:SetDesaturated(it.na or (it.get and not it.get()) or false)
            f:SetAlpha(it.na and 0.45 or 1)
            if sw then if it.na then sw:Disable() else sw:Enable() end end
        end
        return f
    end

    function BUILD.spec(it)
        local f = Row(48, 0, it.current and 0.11 or 0.05)
        local tex, edge = Icon(f, 30, it.icon)
        edge:SetPoint("LEFT", 10, 0)
        local name = Text(f, 14, TEXT); name:SetPoint("TOPLEFT", 52, -8)
        local desc = Text(f, 11, SUB); desc:SetPoint("TOPLEFT", 52, -28); desc:SetWidth(CW - 190); desc:SetWordWrap(false)
        local b = Button(f, it.current and "지금 장비 등록" or "이 스펙으로", 110, function()
            if it.current then Call("SaveSpecSet") else SetSpecializationCompat(it.spec) end
            C_Timer.After(1.5, function() if win:IsShown() then Render() end end)
        end)
        b:SetPoint("RIGHT", -10, 0)
        function f.refresh() name:SetText(it.name); desc:SetText(it.desc); tex:SetTexture(it.icon)
            if it.isHero then tex:SetTexCoord(0, 1, 0, 1); edge:SetAlpha(0) else tex:SetTexCoord(0.07, 0.93, 0.07, 0.93); edge:SetAlpha(1) end
        end
        return f
    end

    function BUILD.check(it)
        local f = Row(30, 34)
        local x = 10
        if it.icon then local t, e = Icon(f, 18, it.icon); e:SetPoint("LEFT", 10, 0); x = 38 end
        local name = Text(f, 12, TEXT); name:SetPoint("LEFT", x, 0); name:SetText(it.name)
        local sw = Switch(f); sw:SetPoint("RIGHT", -10, 0)
        sw:SetScript("OnClick", function() it.set(not it.get()); Changed() end)
        function f.refresh() sw:Draw(it.get()) end
        return f
    end

    function BUILD.slider(it)
        local f = Row(36, 34)
        local name = Text(f, 12, TEXT); name:SetPoint("LEFT", 10, 0); name:SetText(it.name)
        local val = Text(f, 12, GOLD); val:SetPoint("RIGHT", -10, 0)
        local s = CreateFrame("Slider", nil, f)
        s:SetOrientation("HORIZONTAL"); s:SetSize(200, 16); s:SetPoint("RIGHT", -70, 0)
        local track = Rect(s, "BACKGROUND", 0.3, 0.3, 0.32, 1)
        track:SetPoint("LEFT"); track:SetPoint("RIGHT"); track:SetHeight(4)
        s:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
        local t = s:GetThumbTexture(); if t then t:SetSize(9, 16); t:SetVertexColor(GOLD[1], GOLD[2], GOLD[3]) end
        s:SetMinMaxValues(it.lo, it.hi); s:SetValueStep(it.step)
        if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
        s:SetScript("OnValueChanged", function(_, v)
            v = tonumber(("%.3f"):format(math.floor(v / it.step + 0.5) * it.step))
            val:SetText(it.fmt:format(v))
            if not refreshing then it.set(v) end
        end)
        function f.refresh() local v = it.get(); s:SetValue(v); val:SetText(it.fmt:format(v)) end
        return f
    end

    function BUILD.buttons(it)
        local f = Row(34, 34)
        local name = Text(f, 12, TEXT); name:SetPoint("LEFT", 10, 0)
        for i = #it.list, 1, -1 do
            local d = it.list[i]
            local b = Button(f, d[1], 88, function() d[2](); if win:IsShown() then Render() end end)
            b:SetPoint("RIGHT", -10 - (#it.list - i) * 94, 0)
        end
        function f.refresh() name:SetText(type(it.name) == "function" and it.name() or it.name) end
        return f
    end

    function BUILD.colors(it)
        local f = Row(34, 34)
        local name = Text(f, 12, TEXT); name:SetPoint("LEFT", 10, 0); name:SetText(it.name)
        local sw = {}
        local function redraw() for _, s in ipairs(sw) do s.tex:SetColorTexture(it.get(s.key)) end end
        local reset = Button(f, "색 초기화", 80, function() for _, d in ipairs(it.list) do it.set(d[1]) end; redraw() end)
        reset:SetPoint("RIGHT", -10, 0)
        for i, d in ipairs(it.list) do
            local b = Button(f, d[2], 104, function()
                PickColor(function() return it.get(d[1]) end, function(...) it.set(d[1], ...) end, redraw)
            end)
            b:SetPoint("RIGHT", -96 - (#it.list - i) * 108, 0)
            b.fs:ClearAllPoints(); b.fs:SetPoint("LEFT", 26, 0)
            local tex = Rect(b, "OVERLAY", 1, 1, 1, 1); tex:SetSize(14, 14); tex:SetPoint("LEFT", 6, 0)
            sw[i] = { tex = tex, key = d[1] }
        end
        f.refresh = redraw
        return f
    end

    function BUILD.input(it)
        local f = Row(34, 34)
        local name = Text(f, 12, TEXT); name:SetPoint("LEFT", 10, 0); name:SetText(it.name)
        local eb = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        eb:SetSize(180, 22); eb:SetPoint("RIGHT", -12, 0); eb:SetAutoFocus(false); eb:SetMaxLetters(40)
        eb:SetScript("OnTextChanged", function(self, user) if user and it.set then it.set(self:GetText()) end end)
        eb:SetScript("OnEnterPressed", function(self)
            if it.enterSet then it.enterSet(self:GetText()) end
            if it.enter then it.enter() end
            self:ClearFocus(); f.refresh()
        end)
        eb:SetScript("OnEscapePressed", function(self) self:ClearFocus(); f.refresh() end)
        function f.refresh() eb:SetText(it.get()); eb:SetCursorPosition(0) end
        return f
    end

    function BUILD.note(it)
        local f = Row(26, 34, 0)
        local fs = Text(f, 12, SUB)
        fs:SetPoint("TOPLEFT", 10, -7); fs:SetWidth(CW - 60); fs:SetSpacing(3)
        fs:SetText(it.name)
        local h = fs:GetStringHeight()
        if h and h > 0 then f.h = math.ceil(h) + 14; f:SetHeight(f.h) end
        return f
    end

    function BUILD.header(it)
        local f = CreateFrame("Button", nil, body)
        f:SetSize(CW, 30)
        f.h, f.indent = 30, 0
        Rect(f, "BACKGROUND", 0.27, 0.21, 0.11, 1):SetAllPoints()
        Rect(f, "HIGHLIGHT", 1, 1, 1, 0.07):SetAllPoints()
        local sign = Text(f, 14, GOLD, true); sign:SetPoint("LEFT", 10, 0)
        local name = Text(f, 13, GOLD, true); name:SetPoint("LEFT", 28, 0)
        local all = Button(f, "", 80, function()
            local list, any = it.toggles, false
            for _, t in ipairs(list) do if t.get() then any = true end end
            if any then
                it.prev = {}
                for k, t in ipairs(list) do it.prev[k] = t.get() and true or false; t.set(false) end
            else
                for k, t in ipairs(list) do t.set(not it.prev or it.prev[k]) end
            end
            Changed()
        end)
        all:SetSize(80, 22); all:SetPoint("RIGHT", -6, 0)
        local count = Text(f, 11, TEXT); count:SetPoint("RIGHT", all, "LEFT", -10, 0)
        f:SetScript("OnClick", function() collapsed[it.id] = not collapsed[it.id]; Render() end)
        function f.refresh()
            sign:SetText(collapsed[it.id] and "+" or "-")
            name:SetText(it.name)
            local n = 0
            for _, t in ipairs(it.toggles) do if t.get() then n = n + 1 end end
            all:SetShown(#it.toggles > 0)
            all.fs:SetText(n > 0 and "모두 끄기" or "모두 켜기")
            count:SetText(#it.toggles > 0 and (n .. " / " .. #it.toggles .. " 켜짐") or "")
        end
        return f
    end

    ---------------------------------------------------------------- 왼쪽 분류
    local side = CreateFrame("Frame", nil, win)
    side:SetPoint("TOPLEFT", 1, -(TOP_H + 1)); side:SetPoint("BOTTOMLEFT", 1, 1); side:SetWidth(SIDE_W)
    Rect(side, "BACKGROUND", 0.045, 0.042, 0.04, 1):SetAllPoints()
    local tabs = {}
    local sbox = CreateFrame("Frame", nil, side)
    sbox:SetSize(SIDE_W - 16, 28); sbox:SetPoint("TOPLEFT", 8, -10)
    Rect(sbox, "BACKGROUND", 0.17, 0.16, 0.15, 1):SetAllPoints()
    local search = CreateFrame("EditBox", "HanbamSettingsSearch", sbox)
    search:SetPoint("LEFT", 8, 0); search:SetPoint("RIGHT", -8, 0); search:SetHeight(24)
    search:SetFont(fontPath, 12, ""); search:SetTextColor(1, 1, 1); search:SetAutoFocus(false); search:SetMaxLetters(30)
    local ph = Text(sbox, 12, SUB); ph:SetPoint("LEFT", 8, 0); ph:SetText("기능 검색 (예: 부활)")

    for i, c in ipairs(CATS) do
        local t = CreateFrame("Button", nil, side)
        t:SetSize(SIDE_W, 50); t:SetPoint("TOPLEFT", 0, -(48 + (i - 1) * 53))
        t.bg = Rect(t, "BACKGROUND", GOLD[1], GOLD[2], GOLD[3], 0); t.bg:SetAllPoints()
        t.mark = Rect(t, "ARTWORK", GOLD[1], GOLD[2], GOLD[3], 1)
        t.mark:SetPoint("TOPLEFT"); t.mark:SetPoint("BOTTOMLEFT"); t.mark:SetWidth(3)
        Rect(t, "HIGHLIGHT", 1, 1, 1, 0.05):SetAllPoints()
        local _, edge = Icon(t, 30, I(c.icon)); edge:SetPoint("LEFT", 12, 0)
        t.name = Text(t, 14, TEXT); t.name:SetPoint("TOPLEFT", 54, -9); t.name:SetText(c.name)
        local hint = Text(t, 10, SUB); hint:SetPoint("TOPLEFT", 54, -30); hint:SetText(c.hint)
        t:SetScript("OnClick", function()
            selected = i
            search:SetText(""); query = ""
            search:ClearFocus()
            Render(); Scroll(0)
        end)
        tabs[i] = t
    end
    local summary = Text(side, 11, SUB); summary:SetPoint("BOTTOMLEFT", 14, 12)

    ---------------------------------------------------------------- 화면 그리기
    local function Items(src) if type(src) == "function" then return src() end return src end
    local headers = {}
    local function Matches(it)
        local hay = (it.name .. " " .. (it.desc or "")):lower()
        if hay:find(query, 1, true) then return true end
        for _, k in ipairs(Items(it.children) or {}) do
            local n = type(k.name) == "function" and k.name() or k.name
            if n and n:lower():find(query, 1, true) then return true end
        end
        return false
    end

    Render = function()
        refreshing = true
        for _, w in ipairs(shown) do w:Hide() end
        shown = {}
        local y = 0
        local function Place(it)
            local w = widgets[it]
            if not w then w = BUILD[it.kind](it); widgets[it] = w end
            w:ClearAllPoints()
            w:SetPoint("TOPLEFT", w.indent, -y)
            if w.refresh then w.refresh() end
            w:Show()
            shown[#shown + 1] = w
            y = y + w.h + 3
        end
        local found = 0
        for ci, c in ipairs(CATS) do
            if query ~= "" or ci == selected then
                for si, sec in ipairs(c.sections) do
                    local all, list = Items(sec.items), {}
                    for _, it in ipairs(all) do
                        if query == "" or Matches(it) then list[#list + 1] = it end
                    end
                    if #list > 0 then
                        local hid = ci .. "_" .. si
                        local head = headers[hid] or { kind = "header", id = hid }
                        headers[hid] = head
                        head.name = query == "" and sec.title or (c.name .. "  ›  " .. sec.title)
                        head.toggles = {}
                        for _, it in ipairs(all) do
                            if it.get and not it.na then head.toggles[#head.toggles + 1] = it end
                        end
                        if y > 0 then y = y + 8 end
                        Place(head)
                        if query ~= "" or not collapsed[hid] then
                            for _, it in ipairs(list) do
                                found = found + 1
                                Place(it)
                                if it.children and expanded[it.id] then
                                    for _, k in ipairs(Items(it.children)) do Place(k) end
                                    y = y + 4
                                end
                            end
                        end
                    end
                end
            end
        end
        if query ~= "" and found == 0 then
            headers.none = headers.none or { kind = "note", id = "none", name = "찾는 기능이 없어요. 다른 낱말로 검색해 보세요." }
            Place(headers.none)
        end
        for k, t in ipairs(tabs) do
            local on = query == "" and k == selected
            t.mark:SetShown(on)
            t.bg:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], on and 0.13 or 0)
            local col = on and GOLD or TEXT
            t.name:SetTextColor(col[1], col[2], col[3])
        end
        local n, m = 0, 0
        for _, c in ipairs(CATS) do
            for _, sec in ipairs(c.sections) do
                if type(sec.items) == "table" then
                    for _, it in ipairs(sec.items) do
                        if it.get and not it.na then m = m + 1; if it.get() then n = n + 1 end end
                    end
                end
            end
        end
        summary:SetText("켜진 기능  |cff59c76b" .. n .. "|r / " .. m)
        total = math.max(VIEW_H, y + 8)
        body:SetHeight(total)
        Scroll(sf:GetVerticalScroll())
        refreshing = false
    end

    search:SetScript("OnTextChanged", function(self, user)
        local t = self:GetText() or ""
        ph:SetShown(t == "")
        if not user then return end
        query = t:lower():gsub("^%s+", ""):gsub("%s+$", "")
        Render(); Scroll(0)
    end)
    search:SetScript("OnEscapePressed", function(self) self:SetText(""); query = ""; self:ClearFocus(); Render() end)

    ---------------------------------------------------------------- 열기/닫기
    realOpenSettings = function() win:Show(); Render() end
    realToggleSettings = function()
        if win:IsShown() then win:Hide() else realOpenSettings() end
    end
end

local settingsBuilt = false
local function EnsureSettings()
    if settingsBuilt then return realOpenSettings ~= nil end
    settingsBuilt = true
    local ok, err = pcall(BuildSettingsUI)
    if not ok then print("|cffff0000[한밤나는한방]|r 설정창 생성 실패: " .. tostring(err)) end
    return ok and realOpenSettings ~= nil
end
OpenSettings = function() if EnsureSettings() then realOpenSettings() end end
ToggleSettings = function() if EnsureSettings() then realToggleSettings() end end
SlashCmdList["HANBAM_OPTIONS_OPEN"] = ToggleSettings

-- 게임 기본 설정 목록의 안내 페이지 (작게 유지: 설정창 본체는 열 때 만듦)
do
    local fontPath = select(1, GameFontNormal:GetFont())
    local panel = CreateFrame("Frame", "HanbamOptionsPanel", UIParent)
    panel.name = "한밤나는한방"
    panel:Hide() -- 처음엔 숨겨둠 (UIParent 아래에 "보이는 상태"로 두면 컷신/영상이 끝나 UI가 다시 켜질 때마다 OnShow가 불림)
    local ph = panel:CreateFontString(nil, "OVERLAY")
    ph:SetFont(fontPath, 18, "OUTLINE"); ph:SetTextColor(0.92, 0.92, 0.92); ph:SetJustifyH("LEFT")
    ph:SetPoint("TOPLEFT", 16, -16)
    ph:SetText("한밤나는한방")
    local pd = panel:CreateFontString(nil, "OVERLAY")
    pd:SetFont(fontPath, 13, ""); pd:SetTextColor(0.60, 0.62, 0.66); pd:SetJustifyH("LEFT")
    pd:SetPoint("TOPLEFT", 16, -48)
    pd:SetWidth(520)
    pd:SetText("이 항목을 선택하면 설정 창이 바로 열립니다. 창을 닫은 뒤 다시 열려면 아래 버튼을 누르거나 채팅창에 /hb options 를 입력하세요.")
    local pb = CreateFrame("Button", "HanbamOptionsOpenButton", panel)
    pb:SetSize(160, 30)
    pb:SetPoint("TOPLEFT", 16, -96)
    local pbBg = pb:CreateTexture(nil, "BACKGROUND"); pbBg:SetColorTexture(0.16, 0.17, 0.19, 1); pbBg:SetAllPoints()
    local pbHl = pb:CreateTexture(nil, "HIGHLIGHT"); pbHl:SetColorTexture(0.95, 0.68, 0.20, 0.18); pbHl:SetAllPoints()
    local pbf = pb:CreateFontString(nil, "OVERLAY")
    pbf:SetFont(fontPath, 13, ""); pbf:SetTextColor(0.95, 0.68, 0.20)
    pbf:SetPoint("CENTER", 0, 0)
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
end

-- 꺼진 기능은 이벤트/타이머를 등록하지 않도록 한꺼번에 맞춰 줌 (설정 토글을 바꿀 때마다, 로그인 때 호출)
function SGSX.ApplyFeatures()
    if SGSX.ApplyAcct then pcall(SGSX.ApplyAcct) end
    if SGSX.ApplyPartyEvents then pcall(SGSX.ApplyPartyEvents) end
    if SGSX.ApplyLustState then pcall(SGSX.ApplyLustState) end
    if SGSX.ApplyRole then pcall(SGSX.ApplyRole) end
    if SGSX.DelveItemsApply then pcall(SGSX.DelveItemsApply) end
    if SGSX.BresApply then pcall(SGSX.BresApply) end
    if SGSX.DispelApply then pcall(SGSX.DispelApply) end
end
pcall(SGSX.ApplyFeatures)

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
    if SGSX.RangeApply then SGSX.RangeApply() end
    if SGSX.MemApply then SGSX.MemApply() end
    SGSX.ApplyFeatures()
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
                local iconTag = ResolveHeroIcon(info.heroName, info.heroIcon); iconTag = iconTag and (SGSX.HeroTag(iconTag, 16)) or ""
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
            local iconTag = ResolveHeroIcon(info.heroName, info.heroIcon); iconTag = iconTag and (SGSX.HeroTag(iconTag, 16)) or ""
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
            SpecGearSwapDB.seasonFree = nil
            print("|cff00ff00[한밤나는한방]|r 기본값으로 되돌렸습니다. (기본 캐릭터창이 있으면 그 옆에 붙음)")
        elseif a == "free" then
            SpecGearSwapDB.seasonAnchor = false
            print("|cff00ff00[한밤나는한방]|r 어느 창에도 안 붙이고 화면에 고정해 둡니다. (Shift+드래그로 이동)")
        elseif a == "character" then
            SpecGearSwapDB.seasonAnchor = "CharacterFrame"
            SpecGearSwapDB.seasonFree = nil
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
    elseif cmd == "debug" or cmd == "진단" or cmd == "report" then
        if SGSX.DebugReport then SGSX.DebugReport() else print("|cffff0000[한밤나는한방]|r 진단 기능을 불러오지 못했습니다.") end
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
        print("/hb tp 던전이름 [단수]  -- 순간이동 팝업 미리보기 / /hb lust  -- 블러드 바·알림 미리보기")
        print("/hb range [lock|unlock|reset|debug]  -- 대상 거리 표시 / /hb mem [gc]  -- 애드온 메모리 표시")
        print("/hb bres [on|off|reset|debug]  -- 부활 아이콘 위치 확인·이동 / 켜기·끄기")
        print("/hb dispel [on|off|all|move|reset|resetall|right 스킬|middle 스킬|debug]  -- 해제 아이콘(실험판) 테스트 모드·설정")
        print("/hb delveitem [test]  -- 구렁 아이템 버튼 진단 / 구렁 밖에서 모양 확인")
        print("/hb debug (또는 /hb 진단)  -- 문제 제보용 진단 정보 창 (Ctrl+A, Ctrl+C 로 복사해서 보내주세요)")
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
        print("/hb tp 던전이름 [단수]  -- 순간이동 팝업 미리보기 / /hb lust  -- 블러드 바·알림 미리보기")
        print("/hb range [lock|unlock|reset|debug]  -- 대상 거리 표시 / /hb mem [gc]  -- 애드온 메모리 표시")
        print("/hb bres [on|off|reset|debug]  -- 부활 아이콘 위치 확인·이동 / 켜기·끄기")
        print("/hb dispel [on|off|all|move|reset|resetall|right 스킬|middle 스킬|debug]  -- 해제 아이콘(실험판) 테스트 모드·설정")
        print("/hb delveitem [test]  -- 구렁 아이템 버튼 진단 / 구렁 밖에서 모양 확인")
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
function SGSX.ApplyRole()
    local on = SpecGearSwapDB.roleSuggestEnabled ~= false
    for e in ("PLAYER_ENTERING_WORLD PLAYER_ROLES_ASSIGNED GROUP_ROSTER_UPDATE"):gmatch("%S+") do
        if on then roleCheckFrame:RegisterEvent(e) else roleCheckFrame:UnregisterEvent(e) end
    end
end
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

-- ===== 채팅 웹주소 클릭 복사 (로컬 변수 한도 때문에 do 블록 안에 격리) =====
do
    -- 채팅창에 올라온 웹 주소를 파란 [링크]로 바꾸고, 클릭하면 복사창이 열림 (Ctrl+C -> 복사 후 자동 닫힘)
    local function Enabled()
        return not (SpecGearSwapDB and SpecGearSwapDB.chatUrlEnabled == false)
    end

    local function MakeLink(url)
        local trail = url:match("[%.,;:!%?%)%]]+$") or ""
        if trail ~= "" then url = url:sub(1, #url - #trail) end
        if #url < 5 then return url .. trail end
        return "|Haddon:hanbamurl:" .. url .. "|h|cff4da3ff[" .. url .. "]|r|h" .. trail
    end

    local function Linkify(msg)
        -- 이미 하이퍼링크(|H...|h) 안에 있는 건 건드리지 않도록 조각내서 처리
        local out, pos = {}, 1
        while true do
            local s, e = msg:find("|H.-|h.-|h", pos)
            local plain = msg:sub(pos, (s or 0) - 1)
            if not s then plain = msg:sub(pos) end
            plain = plain:gsub("https?://[^%s|]+", MakeLink)
            plain = plain:gsub("(%f[%w])(www%.[%w%-]+%.[^%s|]+)", function(pre, u) return pre .. MakeLink(u) end)
            out[#out + 1] = plain
            if not s then break end
            out[#out + 1] = msg:sub(s, e)
            pos = e + 1
        end
        return table.concat(out)
    end

    local function Filter(_, _, msg, ...)
        if not Enabled() or type(msg) ~= "string" then return false end
        if issecretvalue and issecretvalue(msg) then return false end -- 한밤 전투중 비밀값 보호
        if not msg:find("://", 1, true) and not msg:find("www.", 1, true) then return false end
        local ok, new = pcall(Linkify, msg)
        if ok and new then return false, new, ... end
        return false
    end

    for _, ev in ipairs({
        "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_EMOTE", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER",
        "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER",
        "CHAT_MSG_RAID_WARNING", "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER",
        "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_BN_WHISPER",
        "CHAT_MSG_BN_WHISPER_INFORM", "CHAT_MSG_CHANNEL", "CHAT_MSG_COMMUNITIES_CHANNEL",
    }) do
        local addFilter = ChatFrame_AddMessageEventFilter or (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter)
        if addFilter then addFilter(ev, Filter) end
    end

    StaticPopupDialogs["HANBAM_COPY_URL"] = {
        text = "주소가 선택되어 있어요.\n|cffffd100Ctrl+C|r 로 복사하세요",
        button1 = "닫기",
        hasEditBox = 1,
        editBoxWidth = 360,
        timeout = 0,
        whileDead = 1,
        hideOnEscape = 1,
        preferredIndex = 3,
        OnShow = function(self, url)
            local eb = (self.GetEditBox and self:GetEditBox()) or self.editBox or self.EditBox
            if not eb then return end
            eb:SetText(url or "")
            eb:SetCursorPosition(0)
            eb:HighlightText()
            eb:SetFocus()
            eb:SetScript("OnTextChanged", function(s) if s:GetText() ~= url then s:SetText(url); s:HighlightText() end end)
            eb:SetScript("OnKeyUp", function(_, key)
                if IsControlKeyDown() and key == "C" then C_Timer.After(0.1, function() self:Hide() end) end
            end)
            eb:SetScript("OnEscapePressed", function() self:Hide() end)
            eb:SetScript("OnEnterPressed", function() self:Hide() end)
        end,
    }

    local function ShowCopy(url)
        StaticPopup_Show("HANBAM_COPY_URL", nil, nil, url)
    end

    -- 채팅 링크 클릭 처리: 블리자드 함수를 덮어쓰지 않고 addon 링크 콜백만 사용 (오염 방지)
    EventRegistry:RegisterCallback("SetItemRef", function(_, link)
        local url = type(link) == "string" and link:match("^addon:hanbamurl:(.*)")
        if url then ShowCopy(url) end
    end, SGSX)
end

-- ===== 신화+ 던전 창: 던전 축약 이름 / +단수 / 던전별 점수 표시 (do 블록으로 로컬 변수 격리) =====
do
    local SHORT = {
        { "제나스", "제나스" }, { "정원", "정원" }, { "하늘탑", "하늘탑" }, { "삼두정", "삼두정" },
        { "마이사라", "마이사라" }, { "대학", "대학" }, { "첨탑", "첨탑" }, { "사론", "사론" },
    }

    local function On()
        return not (SpecGearSwapDB and SpecGearSwapDB.mplusIconInfoEnabled == false)
    end

    local function FirstChars(s, n)
        local t, c = {}, 0
        for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
            c = c + 1
            t[c] = ch
            if c >= n then break end
        end
        return table.concat(t)
    end

    local function ShortName(name)
        for _, p in ipairs(SHORT) do
            if name:find(p[1], 1, true) then return p[2] end
        end
        return FirstChars(name, 4)
    end

    local function BestInfo(mapID)
        if not (C_MythicPlus and C_MythicPlus.GetSeasonBestAffixScoreInfoForMap) then return nil end
        local ok, info, overall = pcall(C_MythicPlus.GetSeasonBestAffixScoreInfoForMap, mapID)
        if not ok or type(info) ~= "table" then return nil end
        local level, best = 0, -1
        for _, a in ipairs(info) do
            if (a.score or 0) > best then best = a.score or 0; level = a.level or 0 end
        end
        return level, tonumber(overall) or math.max(best, 0)
    end

    local function Decorate(icon)
        local mapID = icon.mapID
        if not mapID then return end
        if not icon.hbName then
            -- 이름표: 별도 프레임을 위에 올려 "시즌 최고 기록" 글씨보다 앞에 그림
            local tag = CreateFrame("Frame", nil, icon)
            tag:SetFrameLevel(icon:GetFrameLevel() + 20)
            tag:SetPoint("BOTTOMLEFT", icon, "TOPLEFT", 0, 1)
            tag:SetPoint("BOTTOMRIGHT", icon, "TOPRIGHT", 0, 1)
            tag:SetHeight(18)
            local edge = tag:CreateTexture(nil, "BACKGROUND")
            edge:SetColorTexture(0.95, 0.68, 0.20, 1)
            edge:SetAllPoints()
            local bg = tag:CreateTexture(nil, "BORDER")
            bg:SetColorTexture(0.04, 0.04, 0.06, 1)
            bg:SetPoint("TOPLEFT", 1, -1)
            bg:SetPoint("BOTTOMRIGHT", -1, 1)
            icon.hbTag = tag
            icon.hbName = tag:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            icon.hbName:SetPoint("CENTER", tag, "CENTER", 0, 0)
            icon.hbName:SetTextColor(1, 0.95, 0.6)
            icon.hbScore = icon:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
            icon.hbScore:SetPoint("BOTTOM", icon, "BOTTOM", 0, 4)
        end
        if not On() then
            icon.hbTag:Hide(); icon.hbScore:Hide()
            return
        end
        local okN, name = pcall(C_ChallengeMode.GetMapUIInfo, mapID)
        icon.hbName:SetText(okN and name and ShortName(name) or "")
        icon.hbTag:Show()

        local level, score = BestInfo(mapID)
        local hl = icon.HighestLevel
        if hl then
            local t = hl:GetText()
            if t and t:match("^%d+$") then hl:SetText("+" .. t) end
        end
        if score and score > 0 then
            local txt = tostring(math.floor(score + 0.5))
            local okC, color = pcall(C_ChallengeMode.GetSpecificDungeonOverallScoreRarityColor, score)
            if okC and color and color.WrapTextInColorCode then txt = color:WrapTextInColorCode(txt) end
            icon.hbScore:SetText(txt)
            icon.hbScore:Show()
        else
            icon.hbScore:Hide()
        end
    end

    local function Refresh()
        local cf = _G.ChallengesFrame
        if not cf then return end
        if type(cf.DungeonIcons) == "table" then
            for _, icon in ipairs(cf.DungeonIcons) do pcall(Decorate, icon) end
        end
    end

    function SGSX.MplusIconApply()
        local cf = _G.ChallengesFrame
        if cf and cf:IsShown() and cf.Update then pcall(cf.Update, cf) end
        Refresh()
    end

    local hooked = false
    local function TryHook()
        local cf = _G.ChallengesFrame
        if hooked or not cf then return end
        hooked = true
        if cf.Update then hooksecurefunc(cf, "Update", Refresh) end
        cf:HookScript("OnShow", function() C_Timer.After(0, Refresh) end)
        Refresh()
    end

    TryHook()
    local f = CreateFrame("Frame")
    f:RegisterEvent("ADDON_LOADED")
    f:SetScript("OnEvent", function(_, _, addon)
        if addon == "Blizzard_ChallengesUI" then TryHook() end
    end)
end

-- ===== (요약창 제거됨) 최종 보스 처치 후 몹 % 부족 알림 (do 블록으로 로컬 변수 격리) =====
do
    local function DBx() SpecGearSwapDB = SpecGearSwapDB or {}; return SpecGearSwapDB end
    local function AnnOn() return DBx().mplusPctAnnounce ~= false end
    local function Safe(v)
        if issecretvalue and issecretvalue(v) then return nil end
        return v
    end
    local function Col(hex, s) return "|cff" .. hex .. s .. "|r" end
    local function FmtTime(sec)
        local neg = sec < 0
        sec = math.abs(math.floor(sec))
        return (neg and "-" or "") .. string.format("%d:%02d", math.floor(sec / 60), sec % 60)
    end

    local announced, ticker = false, nil
    local lastState

    -- ---------- 현재 쐐기 상태 읽기 ----------
    local function ReadElapsed()
        local first, found
        local timers = GetWorldElapsedTimers and { GetWorldElapsedTimers() } or {}
        for _, id in ipairs(timers) do
            local _, el, tp = GetWorldElapsedTime(id)
            el = Safe(el)
            if el then
                first = first or el
                local chType = (Enum and Enum.WorldElapsedTimerType and Enum.WorldElapsedTimerType.ChallengeMode)
                    or LE_WORLD_ELAPSED_TIMER_TYPE_CHALLENGE_MODE or 2
                if tp == chType then found = el end
            end
        end
        return found or first
    end

    -- 블리자드 쐐기 추적창에 "실제로 보이는" 몹 % 글자(예: 19.37%)를 그대로 읽음.
    -- 계산으로 구한 값이 추적창과 어긋나는 문제를 막으려고, 추적창 글자를 최우선으로 씀.
    local function ScanTrackerPct(frame, depth, needLabel)
        if not frame or depth > (needLabel and 12 or 8) then return nil end
        if frame.GetRegions then
            for _, r in ipairs({ frame:GetRegions() }) do
                if r.GetObjectType and r:GetObjectType() == "FontString" and r:IsVisible() then
                    local txt = Safe(r:GetText())
                    if type(txt) == "string" then
                        if needLabel then
                            -- 다른 쐐기 추적창 애드온: "87.71% Enemy Forces" / "적 병력 87.71%" 같은 글자
                            if txt:find("Enemy") or txt:find("병력") or txt:find("적 세력") then
                                local n = txt:match("(%d+[%.,]%d+)%s*%%") or txt:match("(%d+)%s*%%")
                                if n then return tonumber((n:gsub(",", "."))) end
                            end
                        else
                            local n = txt:match("^%s*(%d+[%.,]?%d*)%s*%%")
                            if n then return tonumber((n:gsub(",", "."))) end
                        end
                    end
                end
            end
        end
        if frame.GetChildren then
            for _, c in ipairs({ frame:GetChildren() }) do
                local v = ScanTrackerPct(c, depth + 1, needLabel)
                if v then return v end
            end
        end
        return nil
    end
    local trkT, trkV = 0, nil
    local function ReadTrackerPct(fallback, force)
        local now = GetTime and GetTime() or 0
        if not force and now - trkT < 2 then return trkV end -- 0.5초마다 UI 전체를 훑지 않도록 2초 캐시 (force=true면 새로 읽음)
        trkT = now
        local ok, v = pcall(function()
            local root = _G.ScenarioObjectiveTracker or _G.ScenarioBlocksFrame or _G.ObjectiveTrackerFrame
            local r = root and ScanTrackerPct(root, 0, false)
            -- 기본 추적창에 값이 없고 API 로도 못 읽을 때만, 화면 전체에서 "Enemy Forces" 글자를 찾음
            if not r and fallback then r = ScanTrackerPct(UIParent, 0, true) end
            return r
        end)
        trkV = (ok and type(v) == "number" and v >= 0 and v <= 100) and v or nil
        return trkV
    end
    SGSX.ReadTrackerPct = ReadTrackerPct

    local function ReadCriteria(force)
        local done, total, pct = 0, 0, nil
        local num
        if C_ScenarioInfo and C_ScenarioInfo.GetScenarioStepInfo then
            local st = C_ScenarioInfo.GetScenarioStepInfo()
            num = st and st.numCriteria
        end
        if not num and C_Scenario and C_Scenario.GetStepInfo then num = select(3, C_Scenario.GetStepInfo()) end
        if not num or not (C_ScenarioInfo and C_ScenarioInfo.GetCriteriaInfo) then return 0, 0, nil end
        for i = 1, num do
            local c = C_ScenarioInfo.GetCriteriaInfo(i)
            if c then
                if c.isWeightedProgress then
                    local qs = Safe(c.quantityString)
                    local q, tq = Safe(c.quantity), Safe(c.totalQuantity)
                    local p
                    -- quantityString 은 % 가 붙어 있어도 정수면 '잡은 병력 수'(예: "542%"), totalQuantity 는 필요 병력 수.
                    -- quantity 는 이미 정수 % 라서 totalQuantity 로 나누면 안 됨 (95 / 569 = 16.7% 로 잘못 나옴)
                    local n
                    if type(qs) == "string" then
                        n = qs:match("^%s*([%d%.]+)")
                        -- 1) "80.23%" 처럼 소수점이 있으면 그 자체가 %
                        if n and n:find("%.") and qs:find("%%") then p = tonumber(n)
                        -- 2) 정수면 병력 수 / 필요 병력 수
                        elseif n and type(tq) == "number" and tq > 0 then p = tonumber(n) / tq * 100 end
                    end
                    -- 3) 문자열을 못 읽으면 quantity(정수 %) 그대로
                    if not p and type(q) == "number" then p = q end
                    -- 100% 인데 목표가 완료 표시가 아니면 잘못 읽은 값이니 버림 (거짓으로 100% 라고 하지 않기)
                    if p and p >= 100 and not c.completed then
                        p = (type(q) == "number" and q < 100) and q or nil
                    end
                    -- 추적창에 보이는 값이 있으면 그것을 우선 사용 (블리자드 표시와 항상 같게)
                    local tpct = ReadTrackerPct(p == nil, force)
                    if tpct then p = tpct end
                    pct = p and math.min(math.max(p, 0), 100) or nil
                else
                    total = total + 1
                    if c.completed then done = done + 1 end
                end
            end
        end
        return done, total, pct
    end

    local function Read(force)
        if not (C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive and C_ChallengeMode.IsChallengeModeActive()) then
            return nil
        end
        local mapID = C_ChallengeMode.GetActiveChallengeMapID()
        if not mapID then return nil end
        local name, _, limit = C_ChallengeMode.GetMapUIInfo(mapID)
        local level = C_ChallengeMode.GetActiveKeystoneInfo()
        local deaths, lost = C_ChallengeMode.GetDeathCount()
        local ok, done, total, pct = pcall(ReadCriteria, force)
        if not ok then done, total, pct = 0, 0, nil end
        return {
            name = name or "?", limit = limit or 0, level = level or 0,
            elapsed = ReadElapsed(), deaths = deaths or 0, lost = lost or 0,
            bossDone = done, bossTotal = total, pct = pct,
        }
    end

    -- ---------- 파티 알림 ----------
    local function SameGuild(unit)
        if UnitIsInMyGuild then return UnitIsInMyGuild(unit) and true or false end
        local mine, theirs = GetGuildInfo("player"), GetGuildInfo(unit)
        return mine ~= nil and mine == theirs
    end

    local function UseKorean()
        if not IsInGuild() then return false end
        local n = 1 -- 나 자신
        for i = 1, GetNumSubgroupMembers() do
            if SameGuild("party" .. i) then n = n + 1 end
        end
        return n >= 3
    end

    -- 쐐기 중에는 애드온이 채팅을 직접 보낼 수 없으므로, 플레이어가 누르는 버튼(보안 버튼)으로 보냄
    local shareBtn, sharePending, shareWatcher
    local function ApplyShare()
        if not sharePending then return end
        if InCombatLockdown() then return end
        local p = sharePending
        sharePending = nil
        if not shareBtn then
            shareBtn = CreateFrame("Button", "HanbamPctShareBtn", UIParent, "SecureActionButtonTemplate,UIPanelButtonTemplate")
            shareBtn:SetSize(260, 36)
            shareBtn:SetPoint("CENTER", UIParent, "CENTER", 0, 170)
            shareBtn:SetFrameStrata("DIALOG")
            shareBtn:RegisterForClicks("AnyUp")
            shareBtn:SetAttribute("useOnKeyDown", false)
            shareBtn:SetAttribute("type", "macro")
            shareBtn:SetScript("PostClick", function(self)
                sharePending = { hide = true }
                ApplyShare()
            end)
        end
        if p.hide then
            shareBtn:Hide()
            return
        end
        shareBtn:SetAttribute("macrotext", p.slash .. " " .. p.msg)
        shareBtn:SetText("파티에 알리기 (몹 " .. string.format("%.1f", p.need) .. "% 남음)")
        shareBtn:Show()
        C_Timer.After(90, function()
            if shareBtn and shareBtn:IsShown() then sharePending = { hide = true }; ApplyShare() end
        end)
    end
    local function QueueShare(p)
        sharePending = p
        if not shareWatcher then
            shareWatcher = CreateFrame("Frame")
            shareWatcher:RegisterEvent("PLAYER_REGEN_ENABLED")
            shareWatcher:SetScript("OnEvent", ApplyShare)
        end
        ApplyShare() -- 전투 중이면 전투가 끝난 뒤에 자동으로 표시
    end

    local function Announce(s, manual)
        if not s or not s.pct then
            if manual then print("|cff00ff00[한밤나는한방]|r 몹 % 정보를 읽을 수 없습니다.") end
            return
        end
        if s.pct >= 100 then
            if manual then print("|cff00ff00[한밤나는한방]|r 몹은 이미 100% 입니다.") end
            return
        end
        if not IsInGroup() then
            if manual then print("|cff00ff00[한밤나는한방]|r 파티가 아니라서 알릴 대상이 없습니다.") end
            return
        end
        local need = math.max(100 - s.pct, 0.1)
        local left = s.elapsed and s.limit > 0 and FmtTime(s.limit - s.elapsed) or "--"
        local msg
        if UseKorean() then
            if s.bossTotal > 0 and s.bossDone >= s.bossTotal then
                msg = string.format("최종 보스 처치! 몹 %.1f%% 더 잡아야 완료돼요 (남은 시간 %s)", need, left)
            else
                msg = string.format("몹 %.1f%% 더 필요해요 (남은 시간 %s)", need, left)
            end
        else
            if s.bossTotal > 0 and s.bossDone >= s.bossTotal then
                msg = string.format("Final boss down. Need %.1f%% more trash to finish (%s left)", need, left)
            else
                msg = string.format("Need %.1f%% more trash (%s left)", need, left)
            end
        end
        -- 쐐기 진행 중에는 애드온이 파티 채팅을 보낼 수 없음(보호된 함수) -> 화면에만 표시
        local locked = false
        if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
            local okL, lk = pcall(C_ChatInfo.InChatMessagingLockdown)
            locked = okL and lk and true or false
        end
        if not locked and C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive then
            local okC, act = pcall(C_ChallengeMode.IsChallengeModeActive)
            locked = okC and act and true or false
        end
        if locked then
            print("|cff00ff00[한밤나는한방]|r " .. msg)
            pcall(function()
                if RaidNotice_AddMessage and RaidWarningFrame then
                    RaidNotice_AddMessage(RaidWarningFrame, msg, ChatTypeInfo["RAID_WARNING"])
                end
            end)
            local slash = (LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)) and "/i" or "/p"
            pcall(QueueShare, { slash = slash, msg = msg, need = need })
            return
        end
        local ch = (LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)) and "INSTANCE_CHAT" or "PARTY"
        pcall(SendChatMessage, msg, ch)
    end

    -- ---------- 갱신 ----------
    local Update
    local function SetTicker(on)
        if on and not ticker then
            ticker = C_Timer.NewTicker(0.5, function() Update() end)
        elseif not on and ticker then
            ticker:Cancel(); ticker = nil
        end
    end

    function Update()
        local s = Read()
        lastState = s
        SetTicker(s ~= nil)
        if not s then return end

        if AnnOn() and not announced and s.bossTotal > 0 and s.bossDone >= s.bossTotal and s.pct and s.pct < 100 then
            announced = true
            -- 마지막 보스 직후에는 추적창 숫자가 아직 갱신 전일 수 있음 (보스도 %를 줌).
            -- 잠깐 기다린 뒤 새로 읽어서, 이미 100%가 됐거나 쐐기가 끝났으면 알리지 않음
            C_Timer.After(1.5, function()
                local s2 = Read(true)
                if s2 and s2.pct and s2.pct < 100 and s2.bossTotal > 0 and s2.bossDone >= s2.bossTotal then
                    Announce(s2, false)
                end
            end)
        end

    end

    -- ---------- 이벤트 / 명령 ----------
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "CHALLENGE_MODE_START", "CHALLENGE_MODE_COMPLETED",
        "CHALLENGE_MODE_RESET", "SCENARIO_CRITERIA_UPDATE", "CHALLENGE_MODE_DEATH_COUNT_UPDATED" }) do
        ev:RegisterEvent(e)
    end
    ev:SetScript("OnEvent", function(_, event)
        if event == "CHALLENGE_MODE_START" or event == "CHALLENGE_MODE_RESET" then announced = false end
        Update()
    end)

    local prevSlash = SGSX.Slash
    function SGSX.Slash(cmd, arg)
        if cmd == "pct" or cmd == "몹" then
            local s = Read(true)
            if not s then print("|cff00ff00[한밤나는한방]|r 쐐기 진행 중에만 쓸 수 있습니다.") else Announce(s, true) end
            return true
        end
        if cmd == "hud" or cmd == "진행창" then
            local a = (arg or ""):lower()
            if a == "debug" then
                if not (C_ScenarioInfo and C_ScenarioInfo.GetCriteriaInfo) then print("|cff00ff00[한밤나는한방]|r 시나리오 정보를 읽을 수 없습니다.") return true end
                local num
                if C_ScenarioInfo.GetScenarioStepInfo then
                    local st = C_ScenarioInfo.GetScenarioStepInfo()
                    num = st and st.numCriteria
                end
                if not num and C_Scenario and C_Scenario.GetStepInfo then num = select(3, C_Scenario.GetStepInfo()) end
                print("|cff00ff00[한밤나는한방]|r 목표 개수 " .. tostring(num))
                print("|cff00ff00[한밤나는한방]|r 추적창에서 읽은 몹 % = " .. tostring(ReadTrackerPct(true)))
                for i = 1, (num or 0) do
                    local c = C_ScenarioInfo.GetCriteriaInfo(i)
                    if c then
                        print(string.format("  #%d %s | 가중치=%s | 수량=%s / %s | 문자열=%s | 완료=%s", i, tostring(c.description),
                            tostring(c.isWeightedProgress), tostring(c.quantity), tostring(c.totalQuantity),
                            tostring(c.quantityString), tostring(c.completed)))
                    end
                end
            end
            return true
        end
        return prevSlash and prevSlash(cmd, arg) or false
    end

    Update()
end

-- ===== 아이템 툴팁 정보: 던전 장비 획득처 / 재료 용도 / 경매장 시세·변동 / 시세차익 (do 블록으로 로컬 변수 격리) =====
do
    local PFX = "|cff00ff00[한밤나는한방]|r "
    local FEE = 0.05 -- 경매 수수료
    local function DBx() SpecGearSwapDB = SpecGearSwapDB or {}; return SpecGearSwapDB end
    local function Acc() HanbamAccountDB = HanbamAccountDB or {}; return HanbamAccountDB end
    local function On(k) return DBx()[k] ~= false end
    local function Safe(v) if issecretvalue and issecretvalue(v) then return nil end return v end
    local function Say(m) print(PFX .. m) end

    local GetInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local GetInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

    ---------------------------------------------------------------- 표시 도우미
    local function Money(c)
        c = math.floor((c or 0) + 0.5)
        local g, s, cc = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
        local out = {}
        if g > 0 then out[#out + 1] = "|cffffd100" .. g .. "|rg" end
        if s > 0 and g < 1000 then out[#out + 1] = "|cffc0c0c0" .. s .. "|rs" end
        if cc > 0 and g == 0 then out[#out + 1] = "|cffb87333" .. cc .. "|rc" end
        if #out == 0 then out[1] = "|cffb873330|rc" end
        return table.concat(out, " ")
    end
    local function Age(t)
        local d = time() - (t or 0)
        if d < 120 then return "방금" end
        if d < 7200 then return math.floor(d / 60) .. "분 전" end
        if d < 172800 then return math.floor(d / 3600) .. "시간 전" end
        return math.floor(d / 86400) .. "일 전"
    end

    ---------------------------------------------------------------- 경매장 가격 저장소
    local function AHT()
        local a = Acc()
        a.ah = a.ah or {}
        local r = GetRealmName() or "?"
        a.ah[r] = a.ah[r] or {}
        return a.ah[r]
    end
    local function Price(id) local e = AHT()[id]; return e and e[1], e end

    local function Record(id, price, now)
        if not id or not price or price <= 0 then return end
        local t = AHT()
        local e = t[id]
        if e then
            if now - e[2] >= 21600 then e[3], e[4] = e[1], e[2] end -- 6시간 이상 지났으면 '이전 가격'으로 보관
            e[1], e[2] = price, now
        else
            t[id] = { price, now }
        end
    end

    ---------------------------------------------------------------- 던전/레이드 장비 획득처 (모험 안내서 색인)
    local ej = { map = {}, n = 0, state = 0 }

    local function LootItemID(j)
        if C_EncounterJournal and C_EncounterJournal.GetLootInfoByIndex then
            local info = C_EncounterJournal.GetLootInfoByIndex(j)
            if type(info) == "table" then return info.itemID end
        end
        if EJ_GetLootInfoByIndex then
            local a = EJ_GetLootInfoByIndex(j)
            if type(a) == "table" then return a.itemID end
            return a
        end
    end

    local function IndexInstance(jid, kind)
        EJ_SelectInstance(jid)
        if EJ_ResetLootFilter then pcall(EJ_ResetLootFilter) end
        pcall(EJ_SetDifficulty, kind == 1 and 16 or 23)
        local iname = EJ_GetInstanceInfo(jid)
        local i = 1
        while i < 40 do
            local ename, _, encID = EJ_GetEncounterInfoByIndex(i, jid)
            if not ename or not encID then break end
            EJ_SelectEncounter(encID)
            if (EJ_GetNumLoot() or 0) == 0 then
                pcall(EJ_SetDifficulty, kind == 1 and 15 or 2) -- 신화 목록이 비면 영웅 난이도로 한 번 더
            end
            for j = 1, (EJ_GetNumLoot() or 0) do
                local id = LootItemID(j)
                if id and not ej.map[id] then
                    ej.map[id] = { iname or "?", ename, kind }
                    ej.n = ej.n + 1
                end
            end
            i = i + 1
        end
    end

    local function BuildEJ()
        if ej.state ~= 0 or not (EJ_SelectInstance and C_ChallengeMode) then return end
        if InCombatLockdown() then C_Timer.After(30, BuildEJ) return end
        ej.state = 1
        local list, seen = {}, {}
        local function Add(jid, kind)
            if jid and jid > 0 and not seen[jid] then
                seen[jid] = true
                list[#list + 1] = { jid, kind }
            end
        end
        local okM, maps = pcall(C_ChallengeMode.GetMapTable)
        if okM and type(maps) == "table" then
            for _, mapID in ipairs(maps) do
                Add(EJ_GetInstanceForMap and EJ_GetInstanceForMap(mapID), 2)
            end
        end
        pcall(function()
            local tier = EJ_GetNumTiers and EJ_GetNumTiers()
            if tier and EJ_SelectTier then
                EJ_SelectTier(tier)
                for idx = 1, 30 do
                    local jid = EJ_GetInstanceByIndex(idx, true)
                    if not jid then break end
                    Add(jid, 1)
                end
                for idx = 1, 30 do
                    local jid = EJ_GetInstanceByIndex(idx, false)
                    if not jid then break end
                    Add(jid, 3)
                end
            end
        end)
        local k = 0
        local function Step()
            k = k + 1
            local e = list[k]
            if not e then ej.state = 2 return end
            pcall(IndexInstance, e[1], e[2])
            C_Timer.After(0.3, Step)
        end
        Step()
    end

    ---------------------------------------------------------------- 전문기술 레시피 읽기 (재료 용도 / 제작 차익)
    local scanning = {}
    local function ScanProfession()
        local T = C_TradeSkillUI
        if not (T and T.GetAllRecipeIDs and T.GetRecipeSchematic) then return end
        if T.IsTradeSkillGuild and T.IsTradeSkillGuild() then return end
        local base = T.GetBaseProfessionInfo and T.GetBaseProfessionInfo()
        local prof = base and Safe(base.professionName)
        if not prof or prof == "" or scanning[prof] then return end
        local a = Acc()
        a.craftScanned = a.craftScanned or {}
        if a.craftScanned[prof] and time() - a.craftScanned[prof] < 600 then return end
        local ids = T.GetAllRecipeIDs()
        if type(ids) ~= "table" or #ids == 0 then return end

        a.use, a.rec = a.use or {}, a.rec or {}
        for rid, u in pairs(a.use) do
            u[prof] = nil
            if next(u) == nil then a.use[rid] = nil end
        end
        for oid, r in pairs(a.rec) do if r[1] == prof then a.rec[oid] = nil end end

        scanning[prof] = true
        local i, nRec = 0, 0
        local function Chunk()
            local stop = math.min(i + 30, #ids)
            while i < stop do
                i = i + 1
                local ok, sch = pcall(T.GetRecipeSchematic, ids[i], false)
                if ok and type(sch) == "table" and sch.outputItemID and sch.reagentSlotSchematics then
                    local rec = { prof, math.max(1, sch.quantityMin or 1) }
                    for _, slot in ipairs(sch.reagentSlotSchematics) do
                        if slot.reagentType == 1 and slot.reagents and slot.reagents[1] then
                            local s = { slot.quantityRequired or 1 }
                            for _, rg in ipairs(slot.reagents) do
                                if rg.itemID then
                                    s[#s + 1] = rg.itemID
                                    local u = a.use[rg.itemID]
                                    if not u then u = {}; a.use[rg.itemID] = u end
                                    local pu = u[prof]
                                    if not pu then pu = { 0 }; u[prof] = pu end
                                    pu[1] = pu[1] + 1
                                    if #pu < 4 and pu[#pu] ~= sch.outputItemID then pu[#pu + 1] = sch.outputItemID end
                                end
                            end
                            rec[#rec + 1] = s
                        end
                    end
                    a.rec[sch.outputItemID] = rec
                    nRec = nRec + 1
                end
            end
            if i < #ids then
                C_Timer.After(0.02, Chunk)
            else
                scanning[prof] = nil
                a.craftScanned[prof] = time()
                Say(prof .. " 레시피 " .. nRec .. "개 저장 (재료 용도·제작 차익에 사용)")
            end
        end
        Chunk()
    end

    ---------------------------------------------------------------- 경매장 가격 저장 (경매장 열 때)
    local scan = { active = false }
    local function ClassOf(id)
        local ok, _, _, _, _, _, classID = pcall(GetInstant, id)
        return ok and classID or nil
    end
    local KEEP = { [0] = true, [3] = true, [5] = true, [7] = true, [8] = true, [9] = true }

    local pop
    local function ShowPopup(n)
        if not pop then
            pop = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
            pop:SetSize(320, 46)
            pop:SetPoint("TOP", UIParent, "TOP", 0, -130)
            pop:SetFrameStrata("FULLSCREEN_DIALOG")
            pop:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            pop:SetBackdropColor(0, 0, 0, 0.8)
            pop:SetBackdropBorderColor(0, 1, 0, 1)
            pop.t = pop:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
            pop.t:SetPoint("CENTER")
        end
        pop.t:SetText("|cff00ff00경매장 시세 갱신 완료|r (" .. n .. "종)")
        pop:Show()
    end

    local function FinishScan(n)
        scan.active = false
        Acc().ahLast = time()
        Say("경매장 가격 " .. n .. "종 저장 완료")
        if n > 0 then ShowPopup(n) end
    end

    local bar
    local function ShowBar()
        if not bar then
            bar = CreateFrame("StatusBar", nil, UIParent)
            bar:SetSize(340, 22)
            bar:SetPoint("TOP", UIParent, "TOP", 0, -100)
            bar:SetFrameStrata("FULLSCREEN_DIALOG")
            bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
            bar:SetStatusBarColor(0.1, 0.6, 0.2, 0.95)
            bar:SetMinMaxValues(0, 1)
            local bg = bar:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0.8)
            bar.t = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            bar.t:SetPoint("CENTER")
            bar:SetScript("OnUpdate", function(self)
                if not scan.active then self:Hide() return end
                if scan.running and (scan.total or 0) > 0 then
                    local f = scan.done / scan.total
                    self:SetValue(f)
                    self.t:SetText(("경매장 가격 저장 중 %d%%"):format(f * 100))
                else
                    local sec = GetTime() - scan.began
                    self:SetValue(math.min(sec / 180, 1))
                    self.t:SetText(("서버 응답 기다리는 중 %d초 (최대 180초)"):format(sec))
                end
            end)
        end
        scan.began, scan.done, scan.total = GetTime(), 0, 0
        bar:Show()
    end

    local function StartScan(force)
        if scan.active then return end
        if not (C_AuctionHouse and C_AuctionHouse.ReplicateItems) then
            Say("이 클라이언트는 경매장 전체 가격 읽기를 지원하지 않는 것 같아요. 경매장에서 카테고리(재료 등)를 열면 보이는 가격이 저장됩니다.")
            return
        end
        local a = Acc()
        if not force and a.ahLast and time() - a.ahLast < 1200 then
            Say("마지막 가격 저장이 " .. Age(a.ahLast) .. "이라 이번엔 건너뜁니다. (/hb ah 로 다시 읽기, 서버 제한 15분)")
            return
        end
                scan.active, scan.running = true, false
        ShowBar()
        scan.token = (scan.token or 0) + 1
        local token = scan.token
        Say("경매장 가격을 읽는 중... 끝날 때까지 잠시 걸려요")
        C_AuctionHouse.ReplicateItems()
        C_Timer.After(180, function() -- 목록이 크면 응답이 늦어서 3분까지 기다림
            if scan.active and scan.token == token and not scan.running then
                scan.active = false
                Say("경매장이 응답하지 않아요. 15분 뒤 경매장을 다시 열거나 /hb ah 를 입력하세요.")
            end
        end)
    end

    local function ProcessReplicate()
        if not scan.active or scan.running then return end
        scan.running = true
        local n = C_AuctionHouse.GetNumReplicateItems() or 0
        if n == 0 then
            scan.running, scan.active = false, false
            Say("경매장 목록이 비어 있어요. 서버 제한(15분)일 수 있어요. 잠시 뒤 /hb ah 로 다시 시도해 보세요.")
            return
        end
        local st, cls, i = {}, {}, 0
        local function Chunk()
            if not scan.active then scan.running = false return end
            local stop = math.min(i + 400, n)
            scan.done, scan.total = i, n
            while i < stop do
                local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID =
                    C_AuctionHouse.GetReplicateItemInfo(i)
                i = i + 1
                if itemID and buyout and buyout > 0 then
                    local c = cls[itemID]
                    if c == nil then
                        c = KEEP[ClassOf(itemID) or -1] and true or false
                        cls[itemID] = c
                    end
                    if c then
                        local cnt = math.max(count or 1, 1)
                        local u = buyout / cnt
                        local s = st[itemID]
                        if not s then
                            st[itemID] = { a = u, A = u, b = buyout, B = buyout, c = cnt, C = cnt, n = 1 }
                        else
                            if u < s.a then s.a = u end
                            if u > s.A then s.A = u end
                            if buyout < s.b then s.b = buyout end
                            if buyout > s.B then s.B = buyout end
                            if cnt < s.c then s.c = cnt end
                            if cnt > s.C then s.C = cnt end
                            s.n = s.n + 1
                        end
                    end
                end
            end
            if i < n then
                C_Timer.After(0.02, Chunk)
                return
            end
            -- 즉시구매가가 '묶음 총액'인지 '개당 가격'인지 데이터로 판별:
            -- 수량이 크게 다른 목록들에서, 총액이면 (가격/수량)이 비슷하고 개당이면 가격 자체가 비슷하다.
            local vTotal, vUnit = 0, 0
            for _, s in pairs(st) do
                if s.n >= 3 and s.C >= s.c * 5 and s.a > 0 and s.b > 0 then
                    if s.A / s.a < s.B / s.b then vTotal = vTotal + 1 else vUnit = vUnit + 1 end
                end
            end
            local unitMode = vUnit > vTotal
            Acc().ahMode = unitMode and "개당" or "총액"
            local now, cnt = time(), 0
            for id, s in pairs(st) do
                Record(id, math.floor(unitMode and s.b or s.a), now)
                cnt = cnt + 1
            end
            scan.running = false
            FinishScan(cnt)
            if cnt == 0 then Say("저장된 가격이 0종이에요. /hb ahtest 결과를 알려 주세요.") end
        end
        Chunk()
    end

    -- 직접 경매장을 검색/탐색할 때 보이는 가격도 저장 (경매장이 전체 읽기를 못 해도 동작)
    local function TakeBrowse(results)
        if type(results) ~= "table" then return end
        local now = time()
        for _, r in ipairs(results) do
            local k = r.itemKey
            local price = Safe(r.minPrice)
            if k and type(price) == "number" and price > 0 and k.itemID and KEEP[ClassOf(k.itemID) or -1] then
                Record(k.itemID, price, now)
            end
        end
    end

    ---------------------------------------------------------------- 툴팁
    local function Fmt(tt, left, right, lr, lg, lb)
        tt:AddDoubleLine(left, right, lr or 0.3, lg or 0.64, lb or 1, 1, 1, 1)
    end

    local function CraftCost(rec)
        local total = 0
        for i = 3, #rec do
            local slot, best = rec[i], nil
            for j = 2, #slot do
                local p = Price(slot[j])
                if p and (not best or p < best) then best = p end
            end
            if not best then return nil end
            total = total + best * slot[1]
        end
        return total / rec[2]
    end

    local EXPAC = { [0] = "오리지널", "불타는 성전", "리치 왕의 분노", "대격변", "판다리아의 안개",
        "드레노어의 전쟁군주", "군단", "격전의 아제로스", "어둠땅", "용군단", "내부전쟁", "한밤" }

    -- 게임은 구렁 획득처를 알려주지 않아서, 구렁 안에서 직접 얻은 장비를 기록해 둠
    local function CurrentDelve()
        local name, _, difficulty = GetInstanceInfo()
        if difficulty == 208 or (C_PartyInfo and C_PartyInfo.IsDelveInProgress and C_PartyInfo.IsDelveInProgress()) then
            return Safe(name)
        end
    end
    local lootFrame = CreateFrame("Frame")
    lootFrame:RegisterEvent("CHAT_MSG_LOOT")
    lootFrame:RegisterEvent("SHOW_LOOT_TOAST")
    lootFrame:SetScript("OnEvent", function(_, event, ...)
        local delve = CurrentDelve()
        if not delve then return end
        local link
        if event == "CHAT_MSG_LOOT" then
            local msg, guid = ..., select(12, ...)
            if Safe(msg) and Safe(guid) and guid == UnitGUID("player") then link = msg end
        else
            local kind, item = ...
            if kind == "item" then link = Safe(item) end
        end
        local id = link and tonumber(link:match("item:(%d+)"))
        if not id then return end
        local classID = select(6, GetInstant(id))
        if classID == 2 or classID == 4 then
            local a = Acc()
            a.delveLoot = a.delveLoot or {}
            a.delveLoot[id] = delve
        end
    end)

    local function AddLines(tt, id)
        local classID = ClassOf(id)

        if On("ttExpac") then
            local expac = select(15, GetInfo(id))
            if expac and EXPAC[expac] then Fmt(tt, "확장팩", EXPAC[expac]) end
        end

        local delve = On("ttSource") and Acc().delveLoot and Acc().delveLoot[id]
        if delve then Fmt(tt, "획득처", "구렁 · |cffff9a1f" .. delve .. "|r") end

        if On("ttSource") and (classID == 2 or classID == 4) then
            local s = ej.map[id]
            if s then
                Fmt(tt, "획득처", s[1] .. " · |cffff9a1f" .. s[2] .. "|r")
                tt:AddLine(s[3] == 1 and "레이드" or (s[3] == 2 and "신화+ 던전" or "던전"), 0.6, 0.6, 0.6)
            end
        end

        local a = Acc()
        if On("ttMat") and a.use and a.use[id] then
            local profs = {}
            for p in pairs(a.use[id]) do profs[#profs + 1] = p end
            table.sort(profs)
            for _, p in ipairs(profs) do
                local pu = a.use[id][p]
                local ex = {}
                for k = 2, #pu do
                    local nm = GetInfo(pu[k])
                    if nm then ex[#ex + 1] = nm elseif C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(pu[k]) end
                end
                local txt = p .. " " .. pu[1] .. "종" .. (#ex > 0 and (": " .. table.concat(ex, ", ")) or "")
                tt:AddLine("|cff4da3ff용도|r  " .. txt, 1, 1, 1, true)
            end
        end

        if On("ttPrice") then
            local p, e = Price(id)
            if p then
                local chg = ""
                if e[3] and e[3] > 0 then
                    local pct = (p - e[3]) / e[3] * 100
                    if math.abs(pct) >= 0.5 then
                        chg = string.format("  %s%.0f%%|r |cff999999(%s 대비)|r",
                            pct > 0 and "|cff66dd66▲" or "|cffff6666▼", math.abs(pct), Age(e[4]))
                    end
                end
                Fmt(tt, "경매 시세", Money(p) .. chg .. "  |cff777777" .. Age(e[2]) .. "|r")
                local sell = select(11, GetInfo(id))
                if sell and sell > 0 then
                    local net = p * (1 - FEE)
                    Fmt(tt, "상인가", Money(sell) .. (net >= sell and "  |cff66dd66경매장이 유리|r" or "  |cffff9a1f상인이 유리|r"))
                end
            end
            local rec = a.rec and a.rec[id]
            if rec and p then
                local cost = CraftCost(rec)
                if cost then
                    local profit = p * (1 - FEE) - cost
                    Fmt(tt, "제작 차익", string.format("재료 %s → %s%s|r", Money(cost),
                        profit >= 0 and "|cff66dd66+" or "|cffff6666-", Money(math.abs(profit))))
                end
            end
        end
    end

    local dbg = { hits = 0, err = nil }
    local function OnItemTooltip(tt, data)
        dbg.hits = dbg.hits + 1
        if not (On("ttExpac") or On("ttSource") or On("ttMat") or On("ttPrice")) then return end
        if InCombatLockdown() or (tt.IsForbidden and tt:IsForbidden()) then return end
        local id = data and Safe(data.id)
        if type(id) ~= "number" then return end
        local ok, err = pcall(AddLines, tt, id)
        if not ok then dbg.err = tostring(err) end
        if DBx().ttDebug then
            local a = Acc()
            local cls = ClassOf(id)
            local p = Price(id)
            tt:AddLine(string.format("[디버그] 분류 %s · 획득처색인 %d(%s)%s · 용도 %s · 시세 %s%s", tostring(cls), ej.n,
                ej.state == 2 and "완료" or (ej.state == 1 and "읽는중" or "대기"), ej.map[id] and " 이 아이템 있음" or " 이 아이템 없음",
                (a.use and a.use[id]) and "있음" or "없음", p and "있음" or "없음", ok and "" or (" · 오류 " .. tostring(err))), 0.55, 0.55, 0.55, true)
        end
        if ok and tt.Show and tt:IsShown() then tt:Show() end -- 높이 갱신
    end

    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItemTooltip)
    end

    ---------------------------------------------------------------- 이벤트
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE",
        "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "REPLICATE_ITEM_LIST_UPDATE",
        "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "COMMODITY_SEARCH_RESULTS_UPDATED" }) do
        ev:RegisterEvent(e)
    end
    local tsPending = false
    local first = true
    ev:SetScript("OnEvent", function(_, event, arg1)
        if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
            if On("ttPrice") then pcall(function() TakeBrowse(C_AuctionHouse.GetBrowseResults()) end) end
            return
        elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
            if On("ttPrice") then pcall(TakeBrowse, arg1) end
            return
        elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
            if On("ttPrice") and type(arg1) == "number" then
                pcall(function()
                    local info = C_AuctionHouse.GetCommoditySearchResultInfo(arg1, 1)
                    local up = info and Safe(info.unitPrice)
                    if type(up) == "number" and up > 0 then Record(arg1, up, time()) end
                end)
            end
            return
        end
        if event == "PLAYER_ENTERING_WORLD" then
            if first and On("ttSource") then first = false; C_Timer.After(20, BuildEJ) end
        elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" then
            if not tsPending and (On("ttMat") or On("ttPrice")) then
                tsPending = true
                C_Timer.After(1.5, function() tsPending = false; pcall(ScanProfession) end)
            end
        elseif event == "AUCTION_HOUSE_SHOW" then
            if On("ttPrice") and On("ttAhAuto") then
                C_Timer.After(3, function()
                    if AuctionHouseFrame and AuctionHouseFrame:IsShown() then StartScan(false) end
                end)
            end
        elseif event == "AUCTION_HOUSE_CLOSED" then
            if scan.active then scan.active = false; scan.running = false end
            if pop then pop:Hide() end
        elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
            pcall(ProcessReplicate)
        end
    end)

    ---------------------------------------------------------------- 명령어
    local prevSlash = SGSX.Slash
    function SGSX.Slash(cmd, arg)
        if cmd == "ah" then
            if not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then
                Say("경매장을 연 상태에서 사용하세요.")
            else
                StartScan(true); Say("경매장 가격을 읽는 중... (서버 제한으로 15분에 한 번만 가능)")
            end
            return true
        elseif cmd == "ahclear" then
            Acc().ah = nil; Acc().ahLast = nil
            Say("저장된 경매장 가격을 지웠습니다.")
            return true
        elseif cmd == "ahtest" then
            if not (C_AuctionHouse and C_AuctionHouse.GetNumReplicateItems) then Say("경매장 데이터를 읽을 수 없습니다.") return true end
            local n = C_AuctionHouse.GetNumReplicateItems() or 0
            Say("복제 목록 " .. n .. "개 (재료류 처음 4개: 이름 / 수량 / 최소입찰 / 즉시구매가)")
            local shown = 0
            for i = 0, math.min(n - 1, 5000) do
                local name, _, count, _, _, _, _, minBid, _, buyout, _, _, _, _, _, _, itemID = C_AuctionHouse.GetReplicateItemInfo(i)
                if itemID and ClassOf(itemID) == 7 then
                    print("  " .. tostring(name) .. " / " .. tostring(count) .. " / " .. tostring(minBid) .. " / " .. tostring(buyout))
                    shown = shown + 1
                    if shown >= 4 then break end
                end
            end
            if shown == 0 then print("  (재료류를 찾지 못했어요. 목록이 비어 있거나 아직 안 받아졌어요)") end
            Say("가격 해석 방식: " .. tostring(Acc().ahMode or "아직 없음"))
            return true
        elseif cmd == "tip" then
            DBx().ttDebug = not DBx().ttDebug
            Say("툴팁 디버그 " .. (DBx().ttDebug and "켬 (아이템 툴팁 맨 아래에 회색 줄이 추가됩니다)" or "끔"))
            Say(string.format("툴팁 후크 호출 %d회 / 마지막 오류: %s", dbg.hits, dbg.err or "없음"))
            return true
        elseif cmd == "mat" or cmd == "재료" then
            local a = Acc()
            local nUse, nRec, nAH = 0, 0, 0
            for _ in pairs(a.use or {}) do nUse = nUse + 1 end
            for _ in pairs(a.rec or {}) do nRec = nRec + 1 end
            for _ in pairs(AHT()) do nAH = nAH + 1 end
            Say(string.format("획득처 색인 %d개(%s) / 재료 %d종 · 레시피 %d개 / 경매 가격 %d종%s",
                ej.n, ej.state == 2 and "완료" or (ej.state == 1 and "읽는 중" or "대기"), nUse, nRec, nAH,
                a.ahLast and (" (갱신 " .. Age(a.ahLast) .. ")") or ""))
            for p, t in pairs(a.craftScanned or {}) do print("  " .. p .. " 읽음 " .. Age(t)) end
            if a.ahMode then print("  경매 즉시구매가 해석: " .. a.ahMode) end
            return true
        end
        return prevSlash and prevSlash(cmd, arg) or false
    end
end

-- =====================================================================
-- 문제 제보용 진단 (/hb debug): 설정, 상태, 최근 이벤트, 이 애드온 오류를 한 번에 모아 복사 가능한 창으로 보여줌
-- =====================================================================
do
    local LOG, LOG_MAX = {}, 40
    local function Log(txt)
        LOG[#LOG + 1] = ("%s %s"):format(date("%H:%M:%S"), txt)
        if #LOG > LOG_MAX then table.remove(LOG, 1) end
    end
    SGSX.Log = Log

    local watcher = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_SPECIALIZATION_CHANGED", "TRAIT_SUB_TREE_CHANGED", "TRAIT_CONFIG_UPDATED",
        "ACTIVE_COMBAT_CONFIG_CHANGED", "LFG_LIST_ACTIVE_ENTRY_UPDATE", "CHALLENGE_MODE_START",
        "CHALLENGE_MODE_COMPLETED", "CHALLENGE_MODE_RESET", "PLAYER_ENTERING_WORLD",
        "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do
        pcall(watcher.RegisterEvent, watcher, e)
    end
    watcher:SetScript("OnEvent", function(_, event, a1, a2)
        if event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
            if a1 == "HanbamNaneunHanbang" then Log(("%s: %s"):format(event, tostring(a2))) end
        else
            Log(event)
        end
    end)

    local function Plain(v)
        if issecretvalue and issecretvalue(v) then return "(secret)" end
        return tostring(v)
    end

    local frame
    local function GetFrame()
        if frame then return frame end
        frame = CreateFrame("Frame", "HanbamDebugFrame", UIParent, "BasicFrameTemplateWithInset")
        frame:SetSize(560, 420)
        frame:SetPoint("CENTER")
        frame:SetFrameStrata("DIALOG")
        frame:SetMovable(true); frame:EnableMouse(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart", frame.StartMoving)
        frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
        frame.TitleText:SetText("한밤나는한방 진단 - 전체 선택(Ctrl+A) 후 복사(Ctrl+C)해서 보내주세요")
        local sf = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 12, -30); sf:SetPoint("BOTTOMRIGHT", -32, 12)
        local eb = CreateFrame("EditBox", nil, sf)
        eb:SetMultiLine(true); eb:SetAutoFocus(false)
        eb:SetFontObject(ChatFontNormal)
        eb:SetWidth(500)
        eb:SetScript("OnEscapePressed", function() frame:Hide() end)
        sf:SetScrollChild(eb)
        frame.edit = eb
        return frame
    end

    function SGSX.DebugReport()
        local out = {}
        local function add(fmt, ...)
            local ok, line = pcall(string.format, fmt, ...)
            out[#out + 1] = ok and line or tostring(fmt)
        end
        local function section(t) out[#out + 1] = ""; out[#out + 1] = "[" .. t .. "]" end

        section("기본")
        local ver = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("HanbamNaneunHanbang", "Version"))
            or (GetAddOnMetadata and GetAddOnMetadata("HanbamNaneunHanbang", "Version")) or "?"
        local gv, gb, gd, gt = GetBuildInfo()
        add("애드온 버전=%s / 게임=%s (빌드 %s, %s, toc %s) / 로케일=%s", tostring(ver), tostring(gv), tostring(gb), tostring(gd), tostring(gt), tostring(GetLocale()))
        local nAddons, nLoaded = 0, 0
        local getNum = (C_AddOns and C_AddOns.GetNumAddOns) or GetNumAddOns
        local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
        if getNum and isLoaded then
            nAddons = getNum()
            for i = 1, nAddons do if isLoaded(i) then nLoaded = nLoaded + 1 end end
        end
        add("애드온 로드됨=%d / 설치=%d / FPS=%.0f", nLoaded, nAddons, GetFramerate() or 0)
        pcall(function()
            UpdateAddOnMemoryUsage()
            add("이 애드온 메모리=%.0f KB", GetAddOnMemoryUsage("HanbamNaneunHanbang") or 0)
        end)

        section("캐릭터/특성")
        local _, classFile = UnitClass("player")
        local specIndex = GetSpecialization and GetSpecialization()
        local specID, specName
        if specIndex then specID, specName = GetSpecializationInfo(specIndex) end
        add("직업=%s / 스펙 index=%s id=%s 이름=%s", tostring(classFile), tostring(specIndex), tostring(specID), tostring(specName))
        if C_ClassTalents and C_ClassTalents.GetActiveHeroTalentSpec then
            local ok, sub = pcall(C_ClassTalents.GetActiveHeroTalentSpec)
            local heroName
            if ok and sub and sub ~= 0 and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetSubTreeInfo then
                local okC, cfg = pcall(C_ClassTalents.GetActiveConfigID)
                if okC and cfg then
                    local okI, info = pcall(C_Traits.GetSubTreeInfo, cfg, sub)
                    heroName = okI and info and info.name
                end
            end
            add("영웅특성 subTreeID=%s 이름=%s", tostring(sub), tostring(heroName))
        else
            add("영웅특성 API 없음")
        end

        section("현재 상태")
        local mplus = C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive and C_ChallengeMode.IsChallengeModeActive()
        local lock
        if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
            local okL, lk = pcall(C_ChatInfo.InChatMessagingLockdown); lock = okL and lk
        end
        add("전투=%s / 파티=%s / 쐐기 진행=%s / 채팅 잠금=%s", tostring(InCombatLockdown()), tostring(IsInGroup()), tostring(mplus), tostring(lock))
        if C_LFGList and C_LFGList.GetActiveEntryInfo then
            local ok, ai = pcall(C_LFGList.GetActiveEntryInfo)
            if ok and type(ai) == "table" then
                local actID = ai.activityIDs and ai.activityIDs[1] or ai.activityID
                add("내 모집글: 활동ID=%s 제목=%s", Plain(actID), Plain(ai.name))
                if SGSX.HostLevelNow then
                    local okH, lv = pcall(SGSX.HostLevelNow, actID)
                    add("모집글 단수 읽기 결과=%s", tostring(okH and lv))
                end
            else
                add("내 모집글: 없음")
            end
        end

        section("설정값 (SpecGearSwapDB)")
        local keys = {}
        for k, v in pairs(SpecGearSwapDB or {}) do
            local t = type(v)
            if t == "boolean" or t == "number" or (t == "string" and #v <= 40) then keys[#keys + 1] = k end
        end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        for i, k in ipairs(keys) do
            if i > 120 then add("... (이하 생략)") break end
            add("%s=%s", tostring(k), tostring(SpecGearSwapDB[k]))
        end

        section("이 애드온 관련 오류 (BugGrabber)")
        local found = 0
        pcall(function()
            if BugGrabber and BugGrabber.GetDB then
                local db = BugGrabber:GetDB()
                for i = #db, 1, -1 do
                    local e = db[i]
                    if e and type(e.message) == "string" and (e.message:find("HanbamNaneunHanbang") or (e.stack and e.stack:find("HanbamNaneunHanbang"))) then
                        found = found + 1
                        add("(%dx) %s", e.counter or 1, e.message:sub(1, 300))
                        if found >= 3 then break end
                    end
                end
            end
        end)
        if found == 0 then add("없음 (BugGrabber가 없으면 확인 불가)") end

        section("최근 이벤트/차단 기록 (오래된 것부터)")
        if #LOG == 0 then add("기록 없음") end
        for _, l in ipairs(LOG) do out[#out + 1] = l end

        local f = GetFrame()
        f.edit:SetText(table.concat(out, "\n"))
        f.edit:SetCursorPosition(0)
        f:Show()
        f.edit:SetFocus()
        f.edit:HighlightText()
    end
end

-- =====================================================================
-- 기본 파티/공격대 프레임에 파티장 왕관 표시
-- =====================================================================
do
    local function Enabled()
        SpecGearSwapDB = SpecGearSwapDB or {}
        return SpecGearSwapDB.leaderMark ~= false
    end

    local function IsLeader(unit)
        if not unit then return false end
        local ok, r = pcall(UnitIsGroupLeader, unit)
        if not ok then return false end
        if issecretvalue and issecretvalue(r) then return false end
        return r and true or false
    end

    local function Mark(frame)
        if not frame or not frame.unit then return end
        if frame.IsForbidden and frame:IsForbidden() then return end
        local tex = frame.hbLeaderMark
        if not tex then
            if not Enabled() then return end
            tex = frame:CreateTexture(nil, "OVERLAY", nil, 7)
            tex:SetSize(14, 14)
            tex:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -3, -3)
            tex:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
            frame.hbLeaderMark = tex
        end
        tex:SetShown(Enabled() and IsLeader(frame.unit))
    end

    local function ForEachFrame(fn)
        for i = 1, 5 do fn(_G["CompactPartyFrameMember" .. i]) end
        for i = 1, 40 do fn(_G["CompactRaidFrame" .. i]) end
        for g = 1, 8 do
            for i = 1, 5 do fn(_G["CompactRaidGroup" .. g .. "Member" .. i]) end
        end
    end

    function SGSX.LeaderMarkApply()
        ForEachFrame(function(f) if f then pcall(Mark, f) end end)
    end

    pcall(function()
        hooksecurefunc("CompactUnitFrame_UpdateAll", function(frame) pcall(Mark, frame) end)
    end)

    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "PARTY_LEADER_CHANGED", "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    ev:SetScript("OnEvent", function()
        SGSX.LeaderMarkApply()
    end)
end

-- =====================================================================
-- 소모품 슬롯: 장신구(사용 효과) + 생명석 + 물약 + 영약 + 물/음식을 한 줄로, 누르면 바로 사용
-- 같은 이름은 가장 높은 제작 등급 하나만 보여줌 / 확장팩·종류·최저 등급·항목별로 고를 수 있음
-- =====================================================================
do
    local CAT_ORDER = { trinket = 1, racial = 2, profession = 2.5, healthstone = 3, potion = 4, flask = 5, food = 6 }
    local PER_ROW, MAX_SLOTS = 10, 20
    local GETINFO = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local INSTANT = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

    local function CS()
        SpecGearSwapDB = SpecGearSwapDB or {}
        SpecGearSwapDB.cs = SpecGearSwapDB.cs or {}
        return SpecGearSwapDB.cs
    end
    local function On() return CS().enabled ~= false end
    local function CatOn(c) local t = CS().cats or {}; return t[c] ~= false end
    local function ExpacOn(bucket)
        local t = CS().expac or {}
        if t[bucket] ~= nil then return t[bucket] end
        return bucket == 11
    end
    local function Bucket(e)
        e = tonumber(e) or 0
        if e >= 11 then return 11 elseif e == 10 then return 10 end
        return 0
    end

    local infoCache = {}
    local needRetry = false
    local function ItemData(id)
        local c = infoCache[id]
        if c then return c end
        local name, link, _, _, _, _, _, _, _, icon, _, classID, subID, _, expac = GETINFO(id)
        if not name then needRetry = true; return nil end
        c = { name = name, icon = icon, classID = classID, subID = subID, expac = expac }
        infoCache[id] = c
        return c
    end

    -- 아이템의 "사용 효과" 주문 ID: 아이템 쿨타임은 이 주문의 쿨타임과 같아서, 전투 중에도 이걸로 표시할 수 있음
    local function UseSpell(id)
        if not (C_Item and C_Item.GetItemSpell) then return nil end
        local ok, _, sid = pcall(C_Item.GetItemSpell, id)
        return ok and sid or nil
    end

    local function Tier(link)
        if not link then return 0 end
        local q
        if C_TradeSkillUI then
            if C_TradeSkillUI.GetItemCraftedQualityByItemInfo then
                local ok, v = pcall(C_TradeSkillUI.GetItemCraftedQualityByItemInfo, link)
                if ok then q = v end
            end
            if not q and C_TradeSkillUI.GetItemReagentQualityByItemInfo then
                local ok, v = pcall(C_TradeSkillUI.GetItemReagentQualityByItemInfo, link)
                if ok then q = v end
            end
        end
        return tonumber(q) or 0
    end

    local function Category(id, d)
        if id == 5512 or id == 224464 or (d.name and d.name:find("생명석", 1, true)) then return "healthstone" end
        if d.classID == 0 then
            if d.subID == 1 then return "potion" end
            if d.subID == 2 or d.subID == 3 then return "flask" end
            if d.subID == 5 then return "food" end
        end
        return nil
    end

    -- 사용할 수 있는(능동) 종족 특성. 배우지 않은 것은 자동으로 빠지고, 패시브는 제외함
    local RACIAL_IDS = {
        20572, 33697, 33702,                       -- 피의 분노
        26297,                                     -- 광폭화
        20549,                                     -- 전투 발구르기
        28730, 25046, 50613, 69179, 80483, 129597, 155145, 202719, 232633, -- 마법 해소(직업별)
        58984,                                     -- 그림자 숨기
        59752,                                     -- 생존 의지
        20589,                                     -- 탈출의 명수
        20594,                                     -- 석화
        59542, 59543, 59544, 59545, 59547, 59548, 121093, 28880, -- 나루의 선물(직업별)
        20577,                                     -- 식인
        7744,                                      -- 포세이큰의 의지
        69041, 69070,                              -- 로켓 연발, 로켓 점프
        107079,                                    -- 진동하는 손바닥
        68992,                                     -- 암흑의 비행
        255647,                                    -- 빛의 심판
        265221,                                    -- 불의 피
        287712,                                    -- 강타
        255654,                                    -- 황소 돌진
        256948,                                    -- 공간 균열
        274738,                                    -- 선조의 부름
        260364,                                    -- 비전 파동
        312411,                                    -- 속임수 보따리
        291944,                                    -- 재생
        357214, 368970,                            -- 용혼술사: 날개 치기, 꼬리 휘두르기
        436344,                                    -- 아제라이트 쇄도
    }
    -- 전문기술 (한밤): 배운 것만 자동으로 나옴
    local PROF_IDS = {
        1223388,  -- 칼 연마 (꼼꼼한 무두질)
        1226037,  -- 고기 베어내기 (섬세한 손질법)
        1223014,  -- 주입된 약초 과부하
        1225392,  -- 주입된 광맥 과부하
        13262,    -- 마력 추출
    }
    -- ID를 확실히 모르는 것은 이름으로 찾음 (배운 것만 잡힘)
    local PROF_NAMES = { "재활용", "마력 추출", "칼 연마", "고기 베어내기" }
    local function SpellName(id)
        if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
        return (GetSpellInfo(id))
    end
    local function SpellIcon(id)
        if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
        return select(3, GetSpellInfo(id))
    end
    local function Known(id)
        if C_SpellBook and C_SpellBook.IsSpellKnown then return C_SpellBook.IsSpellKnown(id) end
        return IsSpellKnown and IsSpellKnown(id)
    end
    local function Passive(id)
        if C_Spell and C_Spell.IsSpellPassive then return C_Spell.IsSpellPassive(id) end
        return IsPassiveSpell and IsPassiveSpell(id)
    end

    -- 스펠북을 직접 훑어서 전문기술 스킬을 찾음 (IsSpellKnown이 false를 주는 특성 스킬 대비)
    local bookCache  -- 스펠북 훑은 결과 저장 (주문을 새로 배우거나 접속할 때만 다시 훑음)
    local function SpellBookProf(force)
        if bookCache and not force then return bookCache end
        local found = {}  -- [spellID] = name
        if not (C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookSkillLineInfo) then return found end
        local want = {}
        for _, id in ipairs(PROF_IDS) do want[id] = true end
        for _, nm in ipairs(PROF_NAMES) do want[nm] = true end
        local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
        for i = 1, C_SpellBook.GetNumSpellBookSkillLines() do
            local li = C_SpellBook.GetSpellBookSkillLineInfo(i)
            if li and li.numSpellBookItems and bank then
                local off = li.itemIndexOffset or 0
                for j = off + 1, off + li.numSpellBookItems do
                    local info = C_SpellBook.GetSpellBookItemInfo(j, bank)
                    local sid = info and (info.actionID or info.spellID)
                    if sid and not info.isPassive and (want[sid] or (info.name and want[info.name])) then
                        found[sid] = info.name or SpellName(sid)
                    end
                end
            end
        end
        if C_SpellBook.GetNumSpellBookSkillLines() > 0 then bookCache = found end
        return found
    end

    local groups, shown = {}, {}  -- groups: 필터 전(종류/확장팩/등급 반영) 전체, shown: 숨김 반영 후

    local function Scan()
        needRetry = false
        local best = {}
        local function consider(id, link)
            if not id then return end
            local inst = INSTANT and { INSTANT(id) } or {}
            local classID = inst[6]
            if classID ~= 0 then return end  -- 소모품만
            local d = ItemData(id)
            if not d then return end
            local cat = Category(id, d)
            if not cat then return end
            local q = Tier(link)
            local key = cat .. ":" .. d.name
            local cur = best[key]
            if not cur or q > cur.q then
                best[key] = { key = key, cat = cat, id = id, name = d.name, icon = d.icon, q = q, expac = Bucket(d.expac), useSpell = UseSpell(id) }
            end
        end
        local lastBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5
        for bag = 0, lastBag do
            local n = (C_Container and C_Container.GetContainerNumSlots(bag)) or 0
            for slot = 1, n do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and info.itemID then consider(info.itemID, info.hyperlink) end
            end
        end
        local list = {}
        for _, g in pairs(best) do
            local ok = CatOn(g.cat)
            if ok and (g.cat == "potion" or g.cat == "flask") and not ExpacOn(g.expac) then ok = false end
            if ok and g.q > 0 and g.q < (CS().minQ or 1) then ok = false end
            if ok then list[#list + 1] = g end
        end
        -- 종족 특성: 배운 능동 주문만
        if CatOn("racial") then
            local seenName = {}
            for _, sid in ipairs(RACIAL_IDS) do
                local okK, known = pcall(Known, sid)
                if okK and known then
                    local okP, pas = pcall(Passive, sid)
                    local nm = SpellName(sid)
                    if nm and not (okP and pas) and not seenName[nm] then
                        seenName[nm] = true
                        list[#list + 1] = { key = "racial:" .. sid, cat = "racial", spell = sid, id = sid, name = nm, icon = SpellIcon(sid), q = 0 }
                    end
                end
            end
        end
        -- 전문기술(한밤): 배운 주문만, 같은 이름은 하나만
        if CatOn("profession") then
            local seenP = {}
            local okB, book = pcall(SpellBookProf)
            if not okB then book = {} end
            local descTries = SGSX.profDescTries or {}
            SGSX.profDescTries = descTries
            local function addProf(sid)
                if not sid then return end
                local okD, desc = pcall(C_Spell.GetSpellDescription, sid)
                if okD and type(desc) == "string" then
                    if desc:find("카즈 알가르", 1, true) or desc:find("용의 섬", 1, true) then return end
                    if desc == "" and (descTries[sid] or 0) < 3 then   -- 설명이 늦게 불러와지면 다시 확인
                        descTries[sid] = (descTries[sid] or 0) + 1
                        if C_Spell.RequestLoadSpellData then C_Spell.RequestLoadSpellData(sid) end
                        needRetry = true
                    end
                end
                local okK, known = pcall(function()
                    if book[sid] or Known(sid) or (IsPlayerSpell and IsPlayerSpell(sid)) then return true end
                    if C_SpellBook and C_SpellBook.IsSpellInSpellBook and Enum and Enum.SpellBookSpellBank then
                        return C_SpellBook.IsSpellInSpellBook(sid, Enum.SpellBookSpellBank.Player, true)
                    end
                end)
                if not (okK and known) then return end
                local nm = SpellName(sid)
                if nm and not seenP[nm] then
                    seenP[nm] = true
                    list[#list + 1] = { key = "profession:" .. nm, cat = "profession", spell = sid, id = sid, name = nm, icon = SpellIcon(sid), q = 0 }
                end
            end
            for _, sid in ipairs(PROF_IDS) do addProf(sid) end
            for sid in pairs(book) do addProf(sid) end
            for _, nm in ipairs(PROF_NAMES) do
                if not seenP[nm] and C_Spell and C_Spell.GetSpellInfo then
                    local okI, info = pcall(C_Spell.GetSpellInfo, nm)
                    if okI and type(info) == "table" and info.spellID then addProf(info.spellID) end
                end
            end
        end
        -- 장신구: 착용 중인 것 중 사용 효과가 있는 것
        if CatOn("trinket") then
            for _, slot in ipairs({ 13, 14 }) do
                local id = GetInventoryItemID("player", slot)
                if id then
                    local d = ItemData(id)
                    local hasUse = C_Item and C_Item.GetItemSpell and C_Item.GetItemSpell(id)
                    if d and hasUse then
                        list[#list + 1] = { key = "trinket:" .. slot, cat = "trinket", id = id, name = d.name, icon = d.icon, q = 0, slot = slot, useSpell = UseSpell(id) }
                    end
                end
            end
        end
        table.sort(list, function(a, b)
            if CAT_ORDER[a.cat] ~= CAT_ORDER[b.cat] then return CAT_ORDER[a.cat] < CAT_ORDER[b.cat] end
            if a.q ~= b.q then return a.q > b.q end
            return a.name < b.name
        end)
        groups = list
        local hidden = CS().hidden or {}
        local out = {}
        for _, g in ipairs(list) do
            if not hidden[g.key] and #out < MAX_SLOTS then out[#out + 1] = g end
        end
        shown = out
    end

    function SGSX.CSList()
        if not InCombatLockdown() then pcall(Scan) end
        return groups
    end

    -------------------------------------------------------------- 화면
    local bar, buttons = nil, {}
    local pendingRender = false

    local function SizeNow() return CS().size or 36 end

    local function MakeBar()
        if bar then return bar end
        bar = CreateFrame("Frame", "HanbamConsumableBar", UIParent)
        bar:SetSize(10, 10)
        bar:SetMovable(true)
        bar:SetClampedToScreen(true)
        local p = CS().point
        if p then bar:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else bar:SetPoint("CENTER", UIParent, "CENTER", 0, -230) end
        return bar
    end

    -- 장신구: 전투 중에는 쿨타임 값이 숨겨질 수 있어, 평소에 길이를 외워 두고 사용하는 순간부터 직접 잽니다
    local running = {}   -- [아이템ID] = { s = 시작, d = 길이 }
    local function Readable(v) return type(v) == "number" and not (issecretvalue and issecretvalue(v)) end
    local function CDLen(g)
        local db = CS()
        db.cdLen = db.cdLen or {}
        if db.cdLen[g.id] then return db.cdLen[g.id] end
        local len
        pcall(function()   -- 툴팁의 "재사용 대기시간" 문구에서 읽기
            for _, line in ipairs(C_TooltipInfo.GetInventoryItem("player", g.slot).lines) do
                for _, text in ipairs({ line.leftText, line.rightText }) do
                    local at = text and text:find("재사용 대기", 1, true)
                    if at then
                        local from = text:sub(math.max(1, at - 30))
                        local m, sec = tonumber(from:match("(%d+)분")), tonumber(from:match("(%d+)초"))
                        if m or sec then len = (m or 0) * 60 + (sec or 0) end
                    end
                end
            end
        end)
        return len
    end
    local function Running(g)
        local r = running[g.id]
        if r and GetTime() < r.s + r.d then return r end
    end
    local function TrinketRead(g)   -- 게임 값이 읽히면 start, dur
        local ok, s, d = pcall(GetInventoryItemCooldown, "player", g.slot)
        if ok and Readable(s) and Readable(d) then
            if d > 30 then   -- 30초 이하는 장신구끼리 공유하는 대기시간이라 외우지 않음
                local db = CS(); db.cdLen = db.cdLen or {}; db.cdLen[g.id] = d
            end
            return s, d
        end
    end

    local function ApplyCooldown(b)
        local g = b.group
        if not g or not b.cd then return end
        if g.slot then
            local s, d = TrinketRead(g)
            if s and d > 1.5 then b.cd:SetCooldown(s, d); return end
            local r = Running(g)
            if r then b.cd:SetCooldown(r.s, r.d)
            elseif s then b.cd:Clear() end
            return
        end
        -- 종족 특성(주문): 전투 중엔 쿨타임 값이 숨겨져 읽을 수 없으므로, 값을 읽지 않고 쿨타임 객체를 그대로 넘겨 표시
        local cdSpell = g.spell or g.useSpell
        if cdSpell and C_Spell and C_Spell.GetSpellCooldownDuration and b.cd.SetCooldownFromDurationObject then
            local gcd = false
            pcall(function()
                local info = C_Spell.GetSpellCooldown(cdSpell)
                if info and not (issecretvalue and issecretvalue(info.isOnGCD)) and info.isOnGCD then gcd = true end
            end)
            if gcd then b.cd:Clear(); return end
            local okD, obj = pcall(C_Spell.GetSpellCooldownDuration, cdSpell)
            if okD and obj then
                local okS = pcall(b.cd.SetCooldownFromDurationObject, b.cd, obj, true)
                if okS then return end
            end
        end
        local ok, start, dur = pcall(function()
            if g.slot then return GetInventoryItemCooldown("player", g.slot) end
            if g.spell then
                local cdi = C_Spell and C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(g.spell)
                if cdi then return cdi.startTime, cdi.duration end
                return 0, 0
            end
            if C_Container and C_Container.GetItemCooldown then return C_Container.GetItemCooldown(g.id) end
            return GetItemCooldown(g.id)
        end)
        if not ok then return end
        if issecretvalue and (issecretvalue(start) or issecretvalue(dur)) then return end
        if start and dur and dur > 1.5 then b.cd:SetCooldown(start, dur) else b.cd:Clear() end
    end

    -- 쿨타임 상태: true=쿨타임 중 / false=사용 가능 / nil=모름(전투 중 숨겨진 값)
    local function CooldownState(g)
        local ok, res = pcall(function()
            local start, dur
            if g.slot then
                local s, d = TrinketRead(g)
                if s and d > 1.5 then return true end
                if Running(g) then return true end
                if s then return false end
                return nil
            elseif g.spell then
                local info = C_Spell and C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(g.spell)
                if not info then return nil end
                start, dur = info.startTime, info.duration
            elseif C_Container and C_Container.GetItemCooldown then
                start, dur = C_Container.GetItemCooldown(g.id)
            else
                start, dur = GetItemCooldown(g.id)
            end
            if issecretvalue and (issecretvalue(start) or issecretvalue(dur)) then return nil end
            if not dur then return nil end
            return dur > 1.5
        end)
        if ok then return res end
        return nil
    end

    -- 전문기술 스킬이 "쿨타임이 있는 스킬인데 지금 쓸 수 있는 상태"인지 (nil=모름)
    local sawCd = {}
    local function ProfReady(g)
        if not g.spell then return false end
        local cd = CooldownState(g)
        if cd == nil then return nil end
        if cd then sawCd[g.spell] = true; return false end
        local hasCd = sawCd[g.spell]
        if not hasCd then
            local okB, base = pcall(function()
                if C_Spell and C_Spell.GetSpellBaseCooldown then return C_Spell.GetSpellBaseCooldown(g.spell) end
                if GetSpellBaseCooldown then return (GetSpellBaseCooldown(g.spell)) end
            end)
            if okB and type(base) == "number" and not (issecretvalue and issecretvalue(base)) and base > 1500 then hasCd = true end
        end
        if not hasCd then return false end
        local usable = true
        pcall(function()
            if C_Spell and C_Spell.IsSpellUsable then
                local u = C_Spell.IsSpellUsable(g.spell)
                if not (issecretvalue and issecretvalue(u)) and u == false then usable = false end
            end
        end)
        return usable
    end

    local function UpdateGlow(b)
        local g = b.group
        local want = false
        if g and g.cat == "profession" and CS().glow ~= false then
            local r = ProfReady(g)
            if r == nil then return end
            want = r
        end
        if not b.glow then return end
        if want and not b.glowOn then
            b.glowOn = true; b.glow:Show(); b.glowAG:Play()
        elseif not want and b.glowOn then
            b.glowOn = false; b.glowAG:Stop(); b.glow:Hide()
        end
    end

    local function UpdateTexts()
        for _, b in ipairs(buttons) do
            local g = b.group
            if g and b:IsShown() then
                local cd = CooldownState(g)
                local dim
                if g.slot or g.spell then
                    b.count:SetText("")
                    dim = cd
                    if g.spell and C_Spell and C_Spell.GetSpellCharges then
                        pcall(function()
                            local ch = C_Spell.GetSpellCharges(g.spell)
                            if not ch then return end
                            local now, max = ch.currentCharges, ch.maxCharges
                            if issecretvalue and (issecretvalue(now) or issecretvalue(max)) then
                                b.count:SetText(now)   -- 숨김 값은 비교하지 않고 그대로 표시만
                            elseif max and max > 1 then
                                b.count:SetText(now)
                                dim = (now == 0)
                            end
                        end)
                    end
                else
                    -- 세 번째 인자(true)=사용 횟수 포함: 생명석처럼 충전 횟수가 있는 물건은 남은 횟수가 나옴
                    local n = 0
                    if C_Item and C_Item.GetItemCount then
                        local okN, v = pcall(C_Item.GetItemCount, g.id, false, true)
                        n = okN and tonumber(v) or 0
                    end
                    b.count:SetText(n)
                    if n == 0 then dim = true else dim = cd end
                end
                -- 쿨타임 중이거나 개수가 0이면 회색으로 흐리게
                if dim ~= nil then
                    b.icon:SetDesaturated(dim)
                    b.icon:SetAlpha(dim and 0.55 or 1)
                end
                ApplyCooldown(b)
                UpdateGlow(b)
            end
        end
    end

    local function NewButton(i)
        local b = CreateFrame("Button", "HanbamConsumableBtn" .. i, MakeBar(), "SecureActionButtonTemplate")
        SGSX.PassRight(b)
        b:RegisterForClicks("AnyUp")
        b:SetAttribute("useOnKeyDown", false)
        b:SetAttribute("type", "macro")
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        b.border = b:CreateTexture(nil, "BACKGROUND")
        b.border:SetPoint("TOPLEFT", -1, 1); b.border:SetPoint("BOTTOMRIGHT", 1, -1)
        b.border:SetColorTexture(0, 0, 0, 0.9)
        b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
        b.cd:SetAllPoints()
        b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        b.count:SetPoint("BOTTOMRIGHT", -2, 2)
        -- 전문기술 스킬을 쓸 수 있게 되면 반짝이는 테두리
        b.glow = b:CreateTexture(nil, "OVERLAY")
        b.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        b.glow:SetBlendMode("ADD")
        b.glow:SetVertexColor(1, 0.85, 0.2)
        b.glow:SetPoint("CENTER", b, "CENTER", 0, 0)
        b.glow:Hide()
        b.glowAG = b.glow:CreateAnimationGroup()
        b.glowAG:SetLooping("BOUNCE")
        local glowAnim = b.glowAG:CreateAnimation("Alpha")
        glowAnim:SetFromAlpha(0.25)
        glowAnim:SetToAlpha(1)
        glowAnim:SetDuration(0.7)
        b.tier = b:CreateTexture(nil, "OVERLAY")
        b.tier:SetSize(14, 14)
        b.tier:SetPoint("TOPLEFT", -2, 2)
        b:SetScript("OnEnter", function(self)
            local g = self.group
            if not g then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            if g.slot then pcall(GameTooltip.SetInventoryItem, GameTooltip, "player", g.slot)
            elseif g.spell then pcall(GameTooltip.SetSpellByID, GameTooltip, g.spell)
            else pcall(GameTooltip.SetItemByID, GameTooltip, g.id) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnDragStart", function()
            if CS().locked ~= false or not IsShiftKeyDown() or InCombatLockdown() then return end
            bar:StartMoving()
            bar.moving = true
        end)
        -- 바는 전투 중 보호 상태라, 실제로 옮기던 중일 때만 멈춤
        local function StopBar()
            if not bar.moving or InCombatLockdown() then return end
            bar.moving = nil
            bar:StopMovingOrSizing()
            local p, _, rp, x, y = bar:GetPoint()
            CS().point = { p, rp, x, y }
        end
        b:SetScript("OnDragStop", StopBar)
        -- 옮기는 중에 전투가 시작되면 잠기기 직전에 멈춤
        b:RegisterEvent("PLAYER_REGEN_DISABLED")
        b:SetScript("OnEvent", StopBar)
        buttons[i] = b
        return b
    end

    local function Render()
        if not On() then
            if bar then bar:Hide() end
            return
        end
        if InCombatLockdown() then pendingRender = true; return end
        pendingRender = false
        pcall(Scan)
        MakeBar()
        local size = SizeNow()
        local gap = 4
        for i, g in ipairs(shown) do
            local b = buttons[i] or NewButton(i)
            b.group = g
            b:SetSize(size, size)
            local col, row = (i - 1) % PER_ROW, math.floor((i - 1) / PER_ROW)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", bar, "TOPLEFT", col * (size + gap), -row * (size + gap))
            b:SetAttribute("macrotext", g.slot and ("/use " .. g.slot) or (g.spell and ("/cast " .. g.name) or ("/use item:" .. g.id)))
            b.icon:SetTexture(g.icon)
            if b.glow then b.glow:SetSize(size * 1.7, size * 1.7) end
            -- 전투 중 안 쓰는 항목(영약·음식·전문기술)은 전투 중에만 숨김 (보호된 버튼이라 상태 드라이버로 처리)
            if CS().combatHide ~= false and (g.cat == "flask" or g.cat == "food" or g.cat == "profession") then
                RegisterStateDriver(b, "visibility", "[combat] hide; show")
            else
                UnregisterStateDriver(b, "visibility")
            end
            if g.q and g.q > 0 then
                local okA = pcall(b.tier.SetAtlas, b.tier, "Professions-ChatIcon-Quality-Tier" .. math.min(g.q, 5))
                b.tier:SetShown(okA)
            else
                b.tier:Hide()
            end
            b:Show()
        end
        for i = #shown + 1, #buttons do
            buttons[i].group = nil
            UnregisterStateDriver(buttons[i], "visibility")
            if buttons[i].glowOn then buttons[i].glowOn = false; buttons[i].glowAG:Stop(); buttons[i].glow:Hide() end
            buttons[i]:Hide()
        end
        local cols = math.min(#shown, PER_ROW)
        local rows = math.ceil(#shown / PER_ROW)
        bar:SetSize(math.max(1, cols * (size + gap) - gap), math.max(1, rows * (size + gap) - gap))
        bar:SetShown(#shown > 0)
        UpdateTexts()
        if needRetry then C_Timer.After(1.5, function() if not InCombatLockdown() then Render() end end) end
    end

    local timerOn = false
    local function Soon()
        if timerOn then return end
        timerOn = true
        C_Timer.After(0.3, function() timerOn = false; Render() end)
    end

    local ev = CreateFrame("Frame")
    local function Register(on)
        local events = { "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED",
            "GET_ITEM_INFO_RECEIVED", "BAG_UPDATE_COOLDOWN", "ACTIONBAR_UPDATE_COOLDOWN", "SPELL_UPDATE_COOLDOWN", "SPELLS_CHANGED" }
        for _, e in ipairs(events) do
            if on then pcall(ev.RegisterEvent, ev, e) else pcall(ev.UnregisterEvent, ev, e) end
        end
        if on then pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")
        else pcall(ev.UnregisterEvent, ev, "UNIT_SPELLCAST_SUCCEEDED") end
    end
    ev:SetScript("OnEvent", function(_, event, unit, _, spellID)
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            if not Readable(spellID) then return end
            for _, g in ipairs(shown) do
                if g.slot and g.useSpell == spellID then
                    local len = CDLen(g)
                    if len and len > 0 then
                        running[g.id] = { s = GetTime(), d = len }
                        UpdateTexts()
                        C_Timer.After(len + 0.1, UpdateTexts)
                    end
                end
            end
            return
        end
        if event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then bookCache = nil end
        if event == "BAG_UPDATE_COOLDOWN" or event == "ACTIONBAR_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_COOLDOWN" then
            UpdateTexts()
        elseif event == "PLAYER_REGEN_ENABLED" then
            if pendingRender then Soon() else UpdateTexts() end
        elseif event == "GET_ITEM_INFO_RECEIVED" then
            if needRetry then Soon() end
        else
            Soon()
        end
    end)

    -- 진단: /hbprof  (전문기술 스킬이 왜 안 뜨는지 확인용)
    SLASH_HBPROF1 = "/hbprof"
    SlashCmdList["HBPROF"] = function()
        print("|cffffd100[한밤] 전문기술 스킬 진단|r")
        for _, sid in ipairs(PROF_IDS) do
            local okK, k = pcall(Known, sid)
            print(("ID %d %s  Known=%s IsPlayerSpell=%s"):format(sid, tostring(SpellName(sid)), tostring(okK and k), tostring(IsPlayerSpell and IsPlayerSpell(sid))))
        end
        local okB, book = pcall(SpellBookProf, true)
        local n = 0
        if okB then for sid, nm in pairs(book) do n = n + 1; print("스펠북에서 찾음:", sid, nm) end end
        print("스펠북에서 찾은 수:", n, " / 표시 중인 슬롯 수:", #shown)
    end

    function SGSX.CSApply()
        Register(On())
        Render()
    end

    -- 로그인 직후엔 아이템 정보가 아직 없을 수 있어서 잠깐 뒤에 시작
    local boot = CreateFrame("Frame")
    boot:RegisterEvent("PLAYER_LOGIN")
    boot:SetScript("OnEvent", function(self)
        self:UnregisterAllEvents()
        C_Timer.After(2, function() pcall(SGSX.CSApply) end)
    end)
end

-- =====================================================================
-- 구렁 입장 시 화면 중앙에 전용 아이템 버튼 표시 (보물 추적자의 은혜 / 희망의 봉화)
-- 구렁 안에 있는 동안 가방에 해당 아이템이 있으면 눌러서 바로 사용할 수 있게 띄움
-- =====================================================================
do
    local ITEM_NAMES = { "보물 추적자의 은혜", "희망의 봉화" }
    local frame, btns
    local pending = false
    local forceShow = false   -- /hb delveitem test: 구렁 밖에서도 모양 확인용으로 강제 표시

    local function Enabled()
        return SpecGearSwapDB == nil or SpecGearSwapDB.delveItems ~= false
    end

    local function InDelve()
        if forceShow then return true end
        local okI, inInst, itype = pcall(IsInInstance)
        if not okI or not inInst then return false end
        -- 구렁은 '시나리오' 형식. 서버에 따라 난이도 번호가 달라도 인식되도록 형식만 봄
        return itype == "scenario"
    end

    -- 가방(0~5)에서 이름으로 아이템 찾기
    local function FindItems()
        local found = {}
        if not (C_Container and C_Container.GetContainerNumSlots) then return found end
        for bag = 0, 5 do
            local n = C_Container.GetContainerNumSlots(bag) or 0
            for slot = 1, n do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and info.itemID then
                    local nm = info.itemName
                    if not nm and info.hyperlink then nm = GetItemInfo(info.hyperlink) end
                    if nm then
                        for i, want in ipairs(ITEM_NAMES) do
                            if nm == want and not found[i] then
                                found[i] = { id = info.itemID, icon = info.iconFileID, name = nm }
                            end
                        end
                    end
                end
            end
        end
        return found
    end

    local function Build()
        if frame then return end
        local font = select(1, GameFontNormal:GetFont())
        frame = CreateFrame("Frame", "HanbamDelveItemFrame", UIParent, "BackdropTemplate")
        SGSX.PassRight(frame)
        frame:SetSize(170, 110)
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 140)
        frame:SetFrameStrata("HIGH")
        frame:SetMovable(true)
        frame:EnableMouse(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
        frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        frame:SetBackdropColor(0.05, 0.05, 0.07, 0.85)
        frame:SetBackdropBorderColor(0.95, 0.68, 0.20, 1)
        frame:Hide()

        local title = frame:CreateFontString(nil, "OVERLAY")
        title:SetFont(font, 13, "OUTLINE"); title:SetTextColor(0.95, 0.68, 0.20)
        title:SetPoint("TOP", 0, -6)
        title:SetText("구렁 아이템")

        local close = CreateFrame("Button", nil, frame)
        close:SetSize(16, 16); close:SetPoint("TOPRIGHT", -3, -3)
        local cx = close:CreateFontString(nil, "OVERLAY"); cx:SetFont(font, 14, "OUTLINE"); cx:SetPoint("CENTER"); cx:SetText("x")
        close:SetScript("OnClick", function() frame.dismissed = true; frame:Hide() end)

        btns = {}
        for i = 1, #ITEM_NAMES do
            local b = CreateFrame("Button", "HanbamDelveItemBtn" .. i, frame, "SecureActionButtonTemplate")
            SGSX.PassRight(b)
            b:SetSize(56, 56)
            b:RegisterForClicks("AnyUp", "AnyDown")
            b:SetAttribute("type", "item")
            b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetAllPoints()
            b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            b.border = b:CreateTexture(nil, "OVERLAY"); b.border:SetColorTexture(0.95, 0.68, 0.20, 1)
            b.border:SetPoint("TOPLEFT", -1, 1); b.border:SetPoint("BOTTOMRIGHT", 1, -1); b.border:SetDrawLayer("BACKGROUND")
            b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetColorTexture(1, 1, 1, 0.25); b.hl:SetAllPoints()
            b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate"); b.cd:SetAllPoints()
            b.lbl = b:CreateFontString(nil, "OVERLAY")
            b.lbl:SetFont(font, 11, "OUTLINE"); b.lbl:SetPoint("TOP", b, "BOTTOM", 0, -3); b.lbl:SetWidth(80)
            b:SetScript("OnEnter", function(self)
                if self.itemID then
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetItemByID(self.itemID)
                    GameTooltip:Show()
                end
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            btns[i] = b
        end
    end

    local function UpdateCooldowns()
        if not (frame and frame:IsShown()) then return end
        for _, b in ipairs(btns) do
            if b:IsShown() and b.itemID and C_Container and C_Container.GetItemCooldown then
                local s, d = C_Container.GetItemCooldown(b.itemID)
                if s and d and d > 0 then b.cd:SetCooldown(s, d) else b.cd:Clear() end
            end
        end
    end

    local function Refresh()
        if InCombatLockdown() then pending = true; return end
        pending = false
        if not Enabled() or not InDelve() then
            if frame then frame:Hide() end
            return
        end
        local found = FindItems()
        Build()
        local shown = 0
        for i, b in ipairs(btns) do
            local it = found[i]
            if it then
                shown = shown + 1
                b.itemID = it.id
                b:SetAttribute("item", "item:" .. it.id)
                b.icon:SetTexture(it.icon)
                b.lbl:SetText(it.name)
                b.lbl:SetTextColor(1, 0.85, 0.4)
                b:ClearAllPoints()
                b:Show()
            else
                b.itemID = nil
                b:Hide()
            end
        end
        if shown == 0 then frame:Hide(); return end
        -- 보이는 버튼만 가운데로 정렬
        local gap, w = 24, 56
        local total = shown * w + (shown - 1) * gap
        local x = -total / 2 + w / 2
        for _, b in ipairs(btns) do
            if b:IsShown() then
                b:SetPoint("CENTER", frame, "CENTER", x, -4)
                x = x + w + gap
            end
        end
        frame:SetWidth(math.max(170, total + 40))
        if not frame.dismissed then frame:Show() end
        UpdateCooldowns()
    end

    local timerOn = false
    local function Soon(delay)
        if timerOn then return end
        timerOn = true
        C_Timer.After(delay or 0.4, function() timerOn = false; pcall(Refresh) end)
    end

    local ev = CreateFrame("Frame")
    ev:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
            if frame then frame.dismissed = false end
            Soon(1.5)
        elseif event == "PLAYER_REGEN_ENABLED" then
            if pending then Soon(0.2) end
        elseif event == "BAG_UPDATE_COOLDOWN" then
            UpdateCooldowns()
        else
            Soon(0.4)
        end
    end)

    function SGSX.DelveItemsApply()
        local on = Enabled()
        for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED", "BAG_UPDATE_COOLDOWN" }) do
            if on then pcall(ev.RegisterEvent, ev, e) else pcall(ev.UnregisterEvent, ev, e) end
        end
        if on then Soon(1) elseif frame then frame:Hide() end
    end

    -- 명령어: /hb delveitem  (진단) / /hb delveitem test  (구렁 밖에서 모양 확인)
    local prevSlash = SGSX.Slash
    function SGSX.Slash(cmd, arg)
        if cmd == "delveitem" or cmd == "구렁아이템" then
            local a = (arg or ""):lower():match("^(%S*)") or ""
            if a == "test" or a == "테스트" then
                forceShow = not forceShow
                if frame then frame.dismissed = false end
                print("|cff00ff00[한밤나는한방]|r 구렁 아이템 테스트 표시 " .. (forceShow and "켜짐 (가방에 아이템이 있으면 구렁 밖에서도 보임)" or "꺼짐"))
                Soon(0.1)
            else
                local okI, inInst, itype = pcall(IsInInstance)
                local name, diff
                pcall(function() local _; name, _, diff = GetInstanceInfo() end)
                print("|cff00ff00[한밤나는한방]|r 구렁 아이템 진단")
                print(("  켜짐=%s  인스턴스 안=%s  형식=%s  이름=%s  난이도번호=%s  구렁으로 인식=%s"):format(
                    tostring(Enabled()), tostring(okI and inInst), tostring(okI and itype), tostring(name), tostring(diff), tostring(InDelve())))
                local found, n = FindItems(), 0
                for i, it in pairs(found) do
                    n = n + 1
                    print(("  가방에서 찾음: %s (번호 %s)"):format(tostring(it.name), tostring(it.id)))
                end
                if n == 0 then print("  가방(0~5번)에서 보물 추적자의 은혜 / 희망의 봉화를 찾지 못했습니다.") end
                print("  구렁 밖에서 모양만 보려면 /hb delveitem test")
            end
            return true
        end
        if prevSlash then return prevSlash(cmd, arg) end
        return false
    end

    local boot = CreateFrame("Frame")
    boot:RegisterEvent("PLAYER_LOGIN")
    boot:SetScript("OnEvent", function(self)
        self:UnregisterAllEvents()
        pcall(SGSX.DelveItemsApply)
    end)
end

-- =====================================================================
-- 부활 아이콘 (전투 부활 + 일반 부활 + 단체 부활): 죽은 파티원 아이콘을 누르면 대상을 안 잡고 바로 부활
--  · 전투 부활  : 드루이드/죽음의 기사/성기사/흑마법사 (전투 중에도 가능, 남은 횟수 표시)
--  · 일반 부활  : 드루이드/성기사/사제/주술사/수도사/기원사 (전투 밖에서만)
--  · 단체 부활  : 죽은 사람이 2명 이상이고 단체 부활 스킬을 배운 경우, 일반 부활 대신 아이콘 1개
--  · 쓸 수 있을 때(자원 충족 + 횟수 + 사거리 안) 노란 글로우 / 자원 부족은 어둡게 / 사거리 밖은 붉게
--  · Shift+좌클릭 드래그로 이동
-- =====================================================================
do
    local BATTLE = {   -- 전투 부활
        DRUID       = 20484,   -- 환생
        DEATHKNIGHT = 61999,   -- 아군 되살리기
        PALADIN     = 391054,  -- 중재
        WARLOCK     = 20707,   -- 영혼석
    }
    local NORMAL = {   -- 일반 부활
        DRUID = 50769,   -- 되살리기
        PALADIN = 7328,  -- 구원
        PRIEST = 2006,   -- 부활
        SHAMAN = 2008,   -- 고대의 영혼
        MONK = 115178,   -- 소생
        EVOKER = 361227, -- 귀환
    }
    local MASS = {     -- 단체 부활 (배운 경우만 사용)
        DRUID = 212040,  -- 소생(Revitalize)
        PALADIN = 212056,-- 사면
        PRIEST = 212036, -- 대규모 부활
        SHAMAN = 212048, -- 고대의 환영
        MONK = 212051,   -- 되살리기(Reawaken)
        EVOKER = 361178, -- 대규모 귀환
    }
    local _, classFile = UnitClass("player")
    local battleID, normalID, massID = BATTLE[classFile], NORMAL[classFile], MASS[classFile]
    SGSX.ResCaps = { battle = battleID ~= nil, normal = normalID ~= nil }   -- 설정창에서 해당 없는 항목을 흐리게

    local SIZE, GAP = 48, 34   -- 아이콘 사이를 넓혀서 닉네임이 서로 안 가리게
    local ROW_W = (SIZE + GAP) * 4 - GAP
    local NAME_W = SIZE + GAP - 4   -- 닉네임 최대 폭 (넘으면 ... 으로 잘림)
    local EVENTS = { "SPELL_UPDATE_CHARGES", "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_USABLE",
        "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED", "PLAYER_REGEN_ENABLED" }
    local anchor, preview, massBtn
    local battleBtns, normalBtns, allBtns = {}, {}, {}
    local built, pending, previewOn, moving = false, false, false, false
    local massMode, normalOn, lastDead = false, false, 0
    local tries = 0

    local function BR()
        SpecGearSwapDB = SpecGearSwapDB or {}
        SpecGearSwapDB.bres = SpecGearSwapDB.bres or {}
        return SpecGearSwapDB.bres
    end
    local function Say(msg) print("|cff00ff00[한밤나는한방]|r " .. msg) end
    local function IsSecret(v) return issecretvalue and issecretvalue(v) end

    -- 쿨타임 그리기 (공유 횟수 풀이 있으면 그걸, 없으면 내 스킬 쿨타임)
    local function UpdateCooldown(b)
        local cd, spell = b.cd, b.spell
        local ok = pcall(function()
            local ch = C_Spell.GetSpellCharges(spell)
            if ch then
                if C_Spell.GetSpellChargeDuration and cd.SetCooldownFromDurationObject then
                    local dur = C_Spell.GetSpellChargeDuration(spell)
                    if dur then cd:SetCooldownFromDurationObject(dur); return end
                end
                if not IsSecret(ch.cooldownStartTime) and not IsSecret(ch.cooldownDuration) then
                    cd:SetCooldown(ch.cooldownStartTime or 0, ch.cooldownDuration or 0)
                end
                return
            end
            if C_Spell.GetSpellCooldownDuration and cd.SetCooldownFromDurationObject then
                local dur = C_Spell.GetSpellCooldownDuration(spell)
                if dur then cd:SetCooldownFromDurationObject(dur); return end
            end
            local info = C_Spell.GetSpellCooldown(spell)
            if info and not IsSecret(info.startTime) and not IsSecret(info.duration) then
                cd:SetCooldown(info.startTime, info.duration)
            end
        end)
        if not ok then cd:Clear() end
    end

    -- 남은 횟수 글자 (0이면 빨강, 횟수가 없는 스킬은 비움)
    local function UpdateCount(b)
        local fs, spell = b.count, b.spell
        local ok = pcall(function()
            local ch = C_Spell.GetSpellCharges(spell)
            if ch and ch.currentCharges ~= nil then
                fs:SetText(ch.currentCharges)
                if not IsSecret(ch.currentCharges) and ch.currentCharges == 0 then
                    fs:SetTextColor(1, 0.25, 0.25)
                else
                    fs:SetTextColor(1, 1, 1)
                end
            else
                fs:SetText("")
            end
        end)
        if not ok then fs:SetText("") end
    end

    -- 쓸 수 있을 때 노란색으로 깜빡이는 테두리
    -- 바깥 틀(g)은 '자원 충족', 안쪽 틀(g.r)은 '사거리 안' 일 때만 보임 → 둘 다 맞아야 반짝임
    local function MakeGlow(parent)
        local g = CreateFrame("Frame", nil, parent)
        g:SetFrameLevel(math.max(0, parent:GetFrameLevel() - 1))
        g:EnableMouse(false)
        g:SetPoint("TOPLEFT", -6, 6)
        g:SetPoint("BOTTOMRIGHT", 6, -6)
        local r = CreateFrame("Frame", nil, g)
        r:SetAllPoints()
        r:SetFrameLevel(g:GetFrameLevel())
        r:EnableMouse(false)
        local t = r:CreateTexture(nil, "BACKGROUND")
        t:SetAllPoints()
        t:SetColorTexture(1, 0.85, 0.1, 0.9)
        local ag = t:CreateAnimationGroup()
        ag:SetLooping("BOUNCE")
        local an = ag:CreateAnimation("Alpha")
        an:SetFromAlpha(1)
        an:SetToAlpha(0.35)
        an:SetDuration(0.6)
        ag:Play()
        g.r = r
        g:SetAlpha(0)
        return g
    end

    -- 사거리 안인지 (게임이 알려주는 값을 그대로 사용, 전투 중 가려진 값도 처리)
    local function GetInRange(spell, unit)
        local r
        pcall(function() r = C_Spell.IsSpellInRange(spell, unit) end)
        if r == nil then
            pcall(function() r = UnitInRange(unit) end)
        end
        return r
    end

    -- 노란 글로우: 자원 충족 + 남은 횟수 + 사거리 안 / 어둡게: 자원 부족·횟수 없음 / 붉게: 사거리 밖
    local function UpdateUsable(b)
        local dim, glow, rng, spell = b.dim, b.glow, b.rng, b.spell
        if b.unit then   -- 단체 부활은 사거리 확인 없음
            local inRange = GetInRange(spell, b.unit)
            local secretR = inRange ~= nil and IsSecret(inRange)
            if secretR and glow.r.SetAlphaFromBoolean then
                glow.r:SetAlphaFromBoolean(inRange, 1, 0)
                rng:SetAlphaFromBoolean(inRange, 0, 0.4)
            elseif secretR or inRange then
                glow.r:SetAlpha(1); rng:SetAlpha(0)
            else
                glow.r:SetAlpha(0); rng:SetAlpha(0.4)
            end
        else
            glow.r:SetAlpha(1); rng:SetAlpha(0)
        end
        local chargesOK
        pcall(function()
            local ch = C_Spell.GetSpellCharges(spell)
            if ch then
                if not IsSecret(ch.currentCharges) then chargesOK = ch.currentCharges > 0 end
            else
                local info = C_Spell.GetSpellCooldown(spell)
                if info and not IsSecret(info.startTime) and not IsSecret(info.duration) then
                    chargesOK = (info.duration or 0) <= 1.5
                end
            end
        end)
        if chargesOK == false then
            dim:SetAlpha(0.65); glow:SetAlpha(0)
            return
        end
        local ok = pcall(function()
            local usable = C_Spell.IsSpellUsable(spell)
            if dim.SetAlphaFromBoolean then
                dim:SetAlphaFromBoolean(usable, 0, 0.65)
                glow:SetAlphaFromBoolean(usable, 1, 0)
            elseif not IsSecret(usable) then
                dim:SetAlpha(usable and 0 or 0.65)
                glow:SetAlpha(usable and 1 or 0)
            else
                dim:SetAlpha(0); glow:SetAlpha(0)
            end
        end)
        if not ok then dim:SetAlpha(0); glow:SetAlpha(0) end
    end

    local function Refresh()
        if not built then return end
        for _, b in ipairs(allBtns) do
            if b:IsShown() then
                UpdateCount(b)
                UpdateCooldown(b)
                UpdateUsable(b)
            end
        end
    end

    -- 사거리 변화는 이벤트가 없어서, 아이콘이 보이는 동안만 0.2초마다 확인 (안 보이면 멈춤)
    local tk = CreateFrame("Frame")
    tk:Hide()
    local acc = 0
    tk:SetScript("OnUpdate", function(_, el)
        acc = acc + el
        if acc < 0.2 then return end
        acc = 0
        for _, bt in ipairs(allBtns) do
            if bt:IsShown() then UpdateUsable(bt) end
        end
    end)

    local function SavePos()
        local p, _, rp, x, y = anchor:GetPoint()
        if p then BR().point = { p, rp, x, y } end
    end

    local function LoadPos()
        anchor:ClearAllPoints()
        local pt = BR().point
        if pt then
            anchor:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4])
        else
            anchor:SetPoint("TOP", UIParent, "TOP", 0, -140)
        end
    end

    -- Shift+좌클릭 드래그로만 이동 (전투 중에는 못 옮김)
    local function DragStart()
        if IsShiftKeyDown() and not InCombatLockdown() then
            moving = true
            anchor:StartMoving()
        end
    end
    local function DragStop()
        if not moving then return end
        moving = false
        anchor:StopMovingOrSizing()
        SavePos()
    end

    local function SetName(b)
        local n
        if b.kind == "mass" then
            n = "단체 부활 " .. lastDead .. "명"
        else
            n = UnitName(b.unit)
        end
        if not n then return end
        b.name:SetWidth(0)
        b.name:SetText(n)
        if b.kind ~= "mass" and b.name:GetStringWidth() > NAME_W then b.name:SetWidth(NAME_W) end
    end

    local function MakeButton(frameName, info, spell, unit, kind, x, r, g, bl, font)
        local b = CreateFrame("Button", frameName, UIParent, "SecureActionButtonTemplate")
        SGSX.PassRight(b)
        b:SetSize(SIZE, SIZE)
        b:SetPoint("TOPLEFT", anchor, "TOPLEFT", x, 0)
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:SetAttribute("type", "spell")
        b:SetAttribute("spell", info.name)
        if unit then b:SetAttribute("unit", unit) end
        b:SetAttribute("shift-type1", "")   -- Shift+좌클릭은 이동 전용 (부활 안 나감)
        b.spell, b.unit, b.kind = spell, unit, kind

        b.border = b:CreateTexture(nil, "BACKGROUND")
        b.border:SetPoint("TOPLEFT", -2, 2)
        b.border:SetPoint("BOTTOMRIGHT", 2, -2)
        b.border:SetColorTexture(r, g, bl, 0.9)   -- 전투=파랑, 일반=초록, 단체=보라

        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.icon:SetTexture(info.iconID)
        b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

        b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
        b.cd:SetAllPoints()
        b.cd:EnableMouse(false)
        if b.cd.SetMouseClickEnabled then b.cd:SetMouseClickEnabled(false) end
        if b.cd.SetMouseMotionEnabled then b.cd:SetMouseMotionEnabled(false) end

        b.glow = MakeGlow(b)

        b.dim = b:CreateTexture(nil, "OVERLAY")
        b.dim:SetAllPoints()
        b.dim:SetColorTexture(0, 0, 0, 1)
        b.dim:SetAlpha(0)

        b.rng = b:CreateTexture(nil, "OVERLAY")   -- 사거리 밖이면 붉게
        b.rng:SetAllPoints()
        b.rng:SetColorTexture(0.8, 0.05, 0.05, 1)
        b.rng:SetAlpha(0)

        b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        b.count:SetPoint("BOTTOMRIGHT", -2, 2)

        b.nameBg = b:CreateTexture(nil, "BACKGROUND", nil, 1)
        b.nameBg:SetColorTexture(0, 0, 0, 0.65)
        b.name = b:CreateFontString(nil, "OVERLAY")
        b.name:SetFont(font, 12, "OUTLINE")
        b.name:SetWordWrap(false)
        b.name:SetPoint("TOP", b, "BOTTOM", 0, -9)
        b.nameBg:SetPoint("TOPLEFT", b.name, "TOPLEFT", -4, 3)
        b.nameBg:SetPoint("BOTTOMRIGHT", b.name, "BOTTOMRIGHT", 4, -3)

        b:RegisterForDrag("LeftButton")
        b:SetScript("OnDragStart", DragStart)
        b:SetScript("OnDragStop", DragStop)
        b:SetScript("OnShow", function(self)
            SetName(self)
            UpdateCount(self)
            UpdateCooldown(self)
            UpdateUsable(self)
            tk:Show()
        end)
        b:SetScript("OnHide", function()
            for _, o in ipairs(allBtns) do
                if o:IsShown() then return end
            end
            tk:Hide()
        end)
        b:Hide()   -- 보임/숨김은 상태 드라이버가 정함
        allBtns[#allBtns + 1] = b
        return b
    end

    local function Build()
        if built then return true end
        if InCombatLockdown() then return false end
        local primary = battleID or normalID
        local pinfo = C_Spell.GetSpellInfo(primary)
        local binfo = battleID and C_Spell.GetSpellInfo(battleID)
        local ninfo = normalID and C_Spell.GetSpellInfo(normalID)
        local minfo = massID and C_Spell.GetSpellInfo(massID)
        if not pinfo or (battleID and not binfo) or (normalID and not ninfo) then return false end
        local font = select(1, GameFontNormal:GetFont())

        anchor = CreateFrame("Frame", "HanbamBresAnchor", UIParent)
        anchor:SetSize(ROW_W, SIZE)
        anchor:SetMovable(true)
        anchor:EnableMouse(false)
        anchor:RegisterForDrag("LeftButton")
        anchor:SetScript("OnDragStart", DragStart)
        anchor:SetScript("OnDragStop", DragStop)
        LoadPos()

        -- 위치 확인용 미리보기 (가짜 아이콘 4개 + 안내 줄)
        preview = CreateFrame("Frame", nil, anchor)
        preview:SetAllPoints()
        preview:Hide()
        local bar = preview:CreateTexture(nil, "BACKGROUND")
        bar:SetColorTexture(0.05, 0.05, 0.07, 0.75)
        bar:SetPoint("TOPLEFT", -4, 24); bar:SetPoint("BOTTOMRIGHT", 4, -34)
        local title = preview:CreateFontString(nil, "OVERLAY")
        title:SetFont(font, 12, "OUTLINE"); title:SetTextColor(0.95, 0.68, 0.20)
        title:SetPoint("BOTTOMLEFT", preview, "TOPLEFT", 0, 6)
        title:SetText("부활 아이콘 위치  (Shift+좌클릭 드래그로 이동)")
        local done = CreateFrame("Button", nil, preview)
        done:SetSize(44, 18)
        done:SetPoint("BOTTOMRIGHT", preview, "TOPRIGHT", 0, 4)
        local dbg = done:CreateTexture(nil, "BACKGROUND"); dbg:SetAllPoints(); dbg:SetColorTexture(0.16, 0.17, 0.19, 1)
        local dhl = done:CreateTexture(nil, "HIGHLIGHT"); dhl:SetAllPoints(); dhl:SetColorTexture(0.95, 0.68, 0.20, 0.25)
        local dfs = done:CreateFontString(nil, "OVERLAY")
        dfs:SetFont(font, 11, ""); dfs:SetPoint("CENTER"); dfs:SetText("완료")
        done:SetScript("OnClick", function() SGSX.BresPreview(false) end)
        for i = 1, 4 do
            local t = preview:CreateTexture(nil, "ARTWORK")
            t:SetSize(SIZE, SIZE)
            t:SetPoint("TOPLEFT", (i - 1) * (SIZE + GAP), 0)
            t:SetTexture(pinfo.iconID)
            t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            t:SetAlpha(0.7)
            local n = preview:CreateFontString(nil, "OVERLAY")
            n:SetFont(font, 12, "OUTLINE")
            n:SetPoint("TOP", t, "BOTTOM", 0, -9)
            n:SetText("파티원" .. i)
            local nb = preview:CreateTexture(nil, "BACKGROUND", nil, 1)
            nb:SetColorTexture(0, 0, 0, 0.65)
            nb:SetPoint("TOPLEFT", n, "TOPLEFT", -4, 3)
            nb:SetPoint("BOTTOMRIGHT", n, "BOTTOMRIGHT", 4, -3)
        end

        for i = 1, 4 do
            local x = (i - 1) * (SIZE + GAP)
            if battleID then
                battleBtns[i] = MakeButton("HanbamBresBtn" .. i, binfo, battleID, "party" .. i, "battle", x, 0.2, 0.6, 1, font)
            end
            if normalID then
                normalBtns[i] = MakeButton("HanbamResBtn" .. i, ninfo, normalID, "party" .. i, "normal", x, 0.3, 0.8, 0.3, font)
            end
        end
        if massID and minfo then
            massBtn = MakeButton("HanbamMassResBtn", minfo, massID, nil, "mass", (ROW_W - SIZE) / 2, 0.7, 0.4, 1, font)
        end
        built = true
        return true
    end

    -- 일반 부활 쪽 표시 방식: 단체 부활 모드면 단체 아이콘 1개, 아니면 죽은 사람마다 1개 (전투 중에는 자동으로 숨김)
    local function ApplyNormalDrivers()
        for i = 1, 4 do
            local b = normalBtns[i]
            if b then
                if normalOn and not massMode then
                    RegisterStateDriver(b, "visibility", "[nocombat,@party" .. i .. ",exists,dead] show; hide")
                else
                    UnregisterStateDriver(b, "visibility")
                    b:Hide()
                end
            end
        end
        if massBtn then
            if normalOn and massMode then
                RegisterStateDriver(massBtn, "visibility", "[nocombat] show; hide")
            else
                UnregisterStateDriver(massBtn, "visibility")
                massBtn:Hide()
            end
        end
    end

    -- 죽은 파티원 수를 세서 단체 부활을 쓸지 정함 (전투 밖에서만 바꿈)
    local function Evaluate()
        if not normalOn or not built or InCombatLockdown() then return end
        local dead = 0
        for i = 1, 4 do
            local u = "party" .. i
            if UnitExists(u) and UnitIsDeadOrGhost(u) then dead = dead + 1 end
        end
        local known = massBtn and massID and IsPlayerSpell(massID)
        local want = (known and dead >= 2) and true or false
        if dead ~= lastDead then
            lastDead = dead
            if massBtn and massBtn:IsShown() then SetName(massBtn) end
        end
        if want ~= massMode then
            massMode = want
            ApplyNormalDrivers()
        end
    end

    local nt = CreateFrame("Frame")   -- 일반 부활을 켜 둔 동안만 0.5초마다 확인
    nt:Hide()
    local nacc = 0
    nt:SetScript("OnUpdate", function(_, el)
        nacc = nacc + el
        if nacc < 0.5 then return end
        nacc = 0
        Evaluate()
    end)

    local ev = CreateFrame("Frame")
    ev:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_ENABLED" then
            if pending then SGSX.BresApply() end
            Evaluate()
        elseif event == "SPELLS_CHANGED" then
            Evaluate()
        end
        Refresh()
    end)

    -- 설정(켜기/끄기)을 실제로 반영. 꺼져 있으면 이벤트를 받지 않고 버튼도 숨김
    function SGSX.BresApply()
        if not (battleID or normalID) then return end
        local bOn = battleID and BR().enabled ~= false
        local nOn = normalID and BR().normalEnabled ~= false
        local any = bOn or nOn
        if not any and not built then return end
        if InCombatLockdown() then
            pending = true
            ev:RegisterEvent("PLAYER_REGEN_ENABLED")
            return
        end
        pending = false
        if any and not Build() then
            tries = tries + 1
            if tries <= 5 then C_Timer.After(2, function() pcall(SGSX.BresApply) end) end
            return
        end
        if built then
            for i = 1, 4 do
                local b = battleBtns[i]
                if b then
                    if bOn then
                        -- 일반 부활도 있는 직업은 전투 중에만 (전투 밖에는 일반 부활이 담당)
                        local cond = normalID and "[combat,@party" .. i .. ",exists,dead] show; hide"
                            or "[@party" .. i .. ",exists,dead] show; hide"
                        RegisterStateDriver(b, "visibility", cond)
                    else
                        UnregisterStateDriver(b, "visibility")
                        b:Hide()
                    end
                end
            end
            normalOn = nOn and true or false
            massMode = false
            ApplyNormalDrivers()
            if normalOn then nt:Show(); Evaluate() else nt:Hide() end
        end
        if any then
            for _, e in ipairs(EVENTS) do pcall(ev.RegisterEvent, ev, e) end
            pcall(ev.RegisterUnitEvent, ev, "UNIT_POWER_UPDATE", "player")
            Refresh()
        else
            for _, e in ipairs(EVENTS) do pcall(ev.UnregisterEvent, ev, e) end
            pcall(ev.UnregisterEvent, ev, "UNIT_POWER_UPDATE")
            tk:Hide()
        end
    end

    -- 위치 확인용 미리보기 켜기/끄기 (on 을 안 주면 반대로 바꿈)
    function SGSX.BresPreview(on)
        if not (battleID or normalID) then
            Say("이 직업은 부활 스킬이 없어서 쓸 수 없습니다.")
            return
        end
        if InCombatLockdown() then Say("전투 중에는 위치를 옮길 수 없습니다.") return end
        if not Build() then Say("스킬 정보를 아직 못 불러왔습니다. 잠시 뒤 다시 시도하세요.") return end
        if on == nil then on = not previewOn end
        previewOn = on and true or false
        preview:SetShown(previewOn)
        anchor:EnableMouse(previewOn)
        if previewOn then Say("Shift+좌클릭으로 끌어서 옮기고, 끝나면 [완료]를 누르세요.") end
    end

    function SGSX.BresResetPos()
        if not (battleID or normalID) then return end
        if InCombatLockdown() then Say("전투 중에는 위치를 옮길 수 없습니다.") return end
        BR().point = nil
        if built then LoadPos() end
        Say("부활 아이콘 위치를 처음으로 되돌렸습니다.")
    end

    -- 명령어: /hb bres [on|off|normal|reset|debug]
    local prevSlash = SGSX.Slash
    function SGSX.Slash(cmd, arg)
        if cmd == "bres" or cmd == "부활" then
            local a = (arg or ""):lower():match("^(%S*)") or ""
            if a == "on" or a == "켜기" then
                BR().enabled = true; BR().normalEnabled = true; SGSX.BresApply(); Say("부활 아이콘 켜짐 (전투/일반)")
            elseif a == "off" or a == "끄기" then
                BR().enabled = false; BR().normalEnabled = false; SGSX.BresApply(); Say("부활 아이콘 꺼짐 (전투/일반)")
            elseif a == "reset" or a == "초기화" then
                SGSX.BresResetPos()
            elseif a == "debug" then
                Say(("직업=%s 전투부활=%s 일반부활=%s 단체부활=%s(배움=%s) 단체모드=%s 죽은수=%d"):format(tostring(classFile),
                    tostring(battleID), tostring(normalID), tostring(massID),
                    tostring(massID and IsPlayerSpell(massID)), tostring(massMode), lastDead))
                for _, b in ipairs(allBtns) do
                    Say(("%s 보임=%s 스킬=%s 대상=%s"):format(b:GetName() or "?", tostring(b:IsShown()),
                        tostring(b:GetAttribute("spell")), tostring(b:GetAttribute("unit"))))
                end
            else
                SGSX.BresPreview()
            end
            return true
        end
        if prevSlash then return prevSlash(cmd, arg) end
        return false
    end

    local boot = CreateFrame("Frame")
    boot:RegisterEvent("PLAYER_LOGIN")
    boot:SetScript("OnEvent", function(self)
        self:UnregisterAllEvents()
        C_Timer.After(1.5, function() pcall(SGSX.BresApply) end)
    end)
end

-- =====================================================================
-- 해제 아이콘: 파티원(나 포함)에게 내가 풀 수 있는 디버프가 걸리면 알림 칸이 나타나고, 누르면 그 사람에게 해제 스킬 시전
--  · 디버프를 직접 읽는 일반 방식 (UNIT_AURA). 새 클라이언트 전용 기능(AuraContainer)에 의존하지 않음 → 사설서버/12.0.x 에서도 동작
--  · 1줄 해제: 내가 풀 수 있는 종류(마법·저주·질병·독) / 2줄 이동 방해: 군중 제어 분류 (성기사 자유의 축복·수도사 범의 욕망)
--  · 칸 안: 내 스킬 아이콘(+쿨타임/자원 어둡게) · 디버프 종류별 테두리 색 · 남은 시간 · 중첩 수 · 닉네임(직업 색)
--  · 칸은 화면 표시용 일반 창이라 전투 중에도 나타났다 사라지고, 클릭은 그 아래 깔아 둔 보이지 않는 시전 버튼이 받음
--  · 좌클릭=해제 / 우클릭·휠클릭=내가 지정한 스킬 / Shift+좌클릭 드래그로 이동 / 기본 꺼짐
-- =====================================================================
;(function()   -- 별도 함수로 감싸 로컬 변수 한도(200개)를 피함
    local SPELLS = {   -- 해제 스킬: 앞쪽일수록 우선 (해제 범위가 넓은 스킬). 배운 것만 사용
        PRIEST  = { 527, 213634 },
        PALADIN = { 4987, 213644 },
        DRUID   = { 88423, 2782 },
        SHAMAN  = { 77130, 51886 },
        MONK    = { 115450, 218164 },
        MAGE    = { 475 },
        EVOKER  = { 360823, 365585, 374251 },
        WARLOCK = { 89808 },   -- 임프(소환수) 주문
    }
    local TYPES = {   -- 스킬별로 풀 수 있는 디버프 종류
        [527] = { Magic = true, Disease = true }, [213634] = { Disease = true },
        [4987] = { Magic = true, Poison = true, Disease = true }, [213644] = { Poison = true, Disease = true },
        [88423] = { Magic = true, Curse = true, Poison = true }, [2782] = { Curse = true, Poison = true },
        [77130] = { Magic = true, Curse = true }, [51886] = { Curse = true },
        [115450] = { Magic = true, Poison = true, Disease = true }, [218164] = { Poison = true, Disease = true },
        [475] = { Curse = true }, [360823] = { Magic = true, Poison = true }, [365585] = { Poison = true },
        [374251] = { Poison = true, Curse = true, Disease = true }, [89808] = { Magic = true },
    }
    local MOVE = {   -- 이동 방해 풀기
        PALADIN = { 1044 },     -- 자유의 축복
        MONK    = { 116841 },   -- 범의 욕망
    }
    local _, classFile = UnitClass("player")
    local rowSpells = { SPELLS[classFile], MOVE[classFile] }
    local list = rowSpells[1]
    SGSX.DispelCaps = { dispel = list ~= nil, move = rowSpells[2] ~= nil }   -- 설정창에서 해당 없는 항목을 흐리게
    local NROW = MOVE[classFile] and 2 or 1
    local UNITS = { "player", "party1", "party2", "party3", "party4" }
    local UNITIDX = {}
    for i, u in ipairs(UNITS) do UNITIDX[u] = i end
    local N, GAP = #UNITS, 6
    local ROWNAME = { "해제", "이동 방해" }
    local COLORS = {   -- 해제 유형별 테두리 색
        Magic   = { 0.20, 0.60, 1.00 },
        Curse   = { 0.70, 0.20, 0.90 },
        Disease = { 0.75, 0.50, 0.10 },
        Poison  = { 0.15, 0.75, 0.25 },
        None    = { 0.80, 0.15, 0.15 },
    }
    local MOVE_COLOR = { 1.00, 0.55, 0.10 }   -- 이동 방해 줄은 주황
    local FILTER_DISPEL, FILTER_CC = "HARMFUL|RAID_PLAYER_DISPELLABLE", "HARMFUL|CROWD_CONTROL"
    local preview
    local Place
    local btns, cells, pcells = { {}, {} }, { {}, {} }, { {}, {} }
    local rowOn = { false, false }
    local built, pending, previewOn, moving = false, false, false, false
    local leftID, tries = {}, 0

    local function DS()
        SpecGearSwapDB = SpecGearSwapDB or {}
        SpecGearSwapDB.dispel = SpecGearSwapDB.dispel or {}
        return SpecGearSwapDB.dispel
    end
    local function Say(msg) print("|cff00ff00[한밤나는한방]|r " .. msg) end
    local function IsSecret(v) return issecretvalue and issecretvalue(v) end
    local function Clean(v)
        if IsSecret(v) then return nil end
        return v
    end

    -- 배운 스킬인지 (흑마법사는 임프 주문이라 소환수 주문책에서 확인)
    local function IsKnown(id)
        local ok, r = pcall(function()
            local bank = (classFile == "WARLOCK") and Enum.SpellBookSpellBank.Pet or Enum.SpellBookSpellBank.Player
            return C_SpellBook.IsSpellKnown(id, bank)
        end)
        if ok then return r end
        return IsPlayerSpell(id)
    end
    local function PickSpell(r)
        local l = rowSpells[r]
        if not l then return nil end
        for _, id in ipairs(l) do
            if IsKnown(id) then return id end
        end
    end

    -- 칸 크기: 가로, 세로, 아이콘
    local function CellSize()
        local n = DS().icon or 40
        return math.max(n + 8, 96), n + 22, n
    end
    -- 1줄=해제, 2줄=이동 방해 (가로 배치면 아래로, 세로 배치면 옆으로)
    local function CellPos(r, i, w, h)
        if DS().vertical then return (r - 1) * (w + GAP), -(i - 1) * (h + GAP) end
        return (i - 1) * (w + GAP), -(r - 1) * (h + GAP)
    end

    local function ClassRGB(unit)
        local _, cls = UnitClass(unit)
        if cls then
            local c = (C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(cls)) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls])
            if c then return c.r, c.g, c.b end
        end
        return 1, 0.82, 0
    end
    local TAGS = { "나", "파티1", "파티2", "파티3", "파티4" }
    local function NameOf(i)
        local unit = UNITS[i]
        if UnitExists(unit) then return (UnitName(unit)) or TAGS[i] end
        return TAGS[i]
    end
    local function ApplyNameColor(fs, unit)
        if DS().classColor == false then fs:SetTextColor(1, 0.82, 0) else fs:SetTextColor(ClassRGB(unit)) end
    end

    -- 위치: 화면 위쪽 가운데(UIParent TOP) 기준 x, y. 전체 묶음의 가로 중앙 정렬
    local function Origin()
        local w = CellSize()
        local tw = DS().vertical and (NROW * w + (NROW - 1) * GAP) or (N * w + (N - 1) * GAP)
        return (DS().x or 0) - tw / 2, DS().y or -250, tw
    end
    local function cursor()
        local x, y = GetCursorPosition()
        local sc = UIParent:GetEffectiveScale()
        return x / sc, y / sc
    end
    local dragger = CreateFrame("Frame")
    local function DragStop()
        dragger:SetScript("OnUpdate", nil)
        moving = false
    end
    -- Shift+좌클릭 드래그로만 이동 (전투 중에는 못 옮김)
    local function DragStart()
        if not IsShiftKeyDown() or InCombatLockdown() then return end
        moving = true
        local lx, ly = cursor()
        dragger:SetScript("OnUpdate", function()
            if InCombatLockdown() then DragStop() return end
            local x, y = cursor()
            local d = DS()
            d.x, d.y = (d.x or 0) + x - lx, (d.y or -250) + y - ly
            lx, ly = x, y
            Place()
        end)
    end

    -- ---------- 디버프 읽기 ----------
    local HAS_C = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    local function GetAura(unit, i, filter)
        if HAS_C then
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, filter)
            if ok then return a end
            return nil
        end
        if UnitAura then   -- 구버전 클라이언트
            local ok, name, icon, count, dtype, duration, expires = pcall(UnitAura, unit, i, filter)
            if ok and name then
                return { name = name, icon = icon, applications = count, dispelName = dtype, duration = duration, expirationTime = expires }
            end
        end
    end

    -- 그 사람에게 걸린 디버프 중 이 줄(해제/이동 방해)에 해당하는 것 하나
    local moveKind, asked = {}, {}
    -- "이동 속도" 뒤 같은 줄에서 "증가"보다 "감소"가 먼저 나올 때만 감속 (받는 피해 감소 등은 제외)
    local function SpeedDown(d)
        for line in d:gmatch("[^\r\n]+") do
            local at = line:find("이동 속도", 1, true)
            while at do
                local dec = line:find("감소", at, true)
                local inc = line:find("증가", at, true)
                if dec and (not inc or dec < inc) then return true end
                at = line:find("이동 속도", at + 1, true)
            end
        end
        return false
    end
    local function TextSnare(text)
        local d = text:lower()
        local function has(w) return d:find(w, 1, true) ~= nil end
        if has("공포") or has("기절") or has("행동 불") or has("혼란") or has("수면") or has("stun") or has("fear") then return false end
        return (has("속박") or has("이동할 수 없") or has("이동 불가") or has("묶") or has("느려")
            or SpeedDown(d) or has("rooted") or has("immobil")
            or (has("movement speed") and (has("reduc") or has("slow")))) and true or false
    end
    -- 화면에 뜨는 디버프 툴팁 문장 (첫 줄인 이름은 뺌). 게임이 숨기면 nil
    local function TipText(unit, i)
        local ok, text = pcall(function()
            local data = C_TooltipInfo.GetUnitDebuff(unit, i, "HARMFUL")
            local out = {}
            for n = 2, #data.lines do
                local t = data.lines[n].leftText
                if t then
                    if issecretvalue and issecretvalue(t) then return nil end
                    out[#out + 1] = t
                end
            end
            return table.concat(out, "\n")
        end)
        if ok and text and text ~= "" then return text end
    end
    local function IsRootSnare(id)
        if not id then return false end
        if moveKind[id] ~= nil then return moveKind[id] end
        local ok, d = pcall(C_Spell.GetSpellDescription, id)
        if not ok or type(d) ~= "string" or IsSecret(d) then return false end
        if d == "" then   -- 설명이 아직 안 불러와짐: 요청하고 잠시 뒤 다시 확인
            if not asked[id] then
                asked[id] = true
                if C_Spell.RequestLoadSpellData then C_Spell.RequestLoadSpellData(id) end
                C_Timer.After(0.3, function() if SGSX.DispelScan then SGSX.DispelScan() end end)
            end
            return false
        end
        moveKind[id] = TextSnare(d)
        return moveKind[id]
    end
    -- 전투 중 디버프 번호가 숨겨질 때: 실제 이동 속도(기본 7)가 줄었거나, 내가 속박에 걸렸는지로 판단
    local function Slowed(unit)
        local ok, res = pcall(function()
            if unit == "player" and C_LossOfControl then
                for i = 1, (C_LossOfControl.GetActiveLossOfControlDataCount() or 0) do
                    local d = C_LossOfControl.GetActiveLossOfControlData(i)
                    if d and not IsSecret(d.locType) and d.locType == "ROOT" then return true end
                end
            end
            if UnitIsDeadOrGhost(unit) or not UnitIsVisible(unit) then return false end
            local _, run = GetUnitSpeed(unit)
            if type(run) ~= "number" or IsSecret(run) then return false end
            return run < 6.6
        end)
        return ok and res == true
    end
    -- 한밤 1시즌 파이어스톰에서 제공된 이동 방해 디버프 ID
    local SEASON_MOVE = {
        [1214038] = true, [1259794] = true, [1269283] = true,
        [1258997] = true, [1258437] = true, [1277343] = true,
    }
    -- 해제 가능한 오라 중 우선 표시할 기술. 시전 준비 ID는 제외한다.
    local SEASON_PRIORITY = {
        [468966] = 3, [1256008] = 3, [1259255] = 3, [1216298] = 3,
        [1277557] = 3, [1215803] = 3, [1258434] = 3, [1277343] = 3,
        [1214038] = 2, [1259794] = 3, [1269283] = 3, [1258997] = 3,
        [1258437] = 2, [1255187] = 2, [1262411] = 2, [1280330] = 2,
        -- 암영의 가시 조각은 위치 확인이 필요하므로 추천 순위를 낮춘다.
        [1284627] = -1,
    }
    local function FindAura(r, unit)
        local spell = leftID[r]
        if not spell then return nil end
        local okEx, ex = pcall(UnitExists, unit)
        if not okEx or not ex then return nil end
        local mine = TYPES[spell]
        local set
        if HAS_C and r == 1 then   -- 게임이 직접 '내가 풀 수 있음/군중 제어' 로 표시한 디버프 목록
            set = {}
            for i = 1, 40 do
                local a = GetAura(unit, i, FILTER_DISPEL)
                if not a then break end
                local id = Clean(a.auraInstanceID)
                if id then set[id] = true end
            end
        end
        local best, bestRank
        for i = 1, 40 do
            local a = GetAura(unit, i, "HARMFUL")
            if not a then break end
            local dn = Clean(a.dispelName)
            local id = Clean(a.auraInstanceID)
            local hit = false
            if r == 1 then
                hit = DS().showAll or (id and set and set[id]) or (dn and mine and mine[dn]) or false
            else
                local sid = Clean(a.spellId)
                -- 일반 감속과 치유로 제거하는 효과는 이동 방해 추천에서 제외한다.
                hit = sid ~= nil and SEASON_MOVE[sid] == true
            end
            if hit then
                local sid = Clean(a.spellId)
                local rank = sid and SEASON_PRIORITY[sid] or 0
                if r == 2 and sid and SEASON_MOVE[sid] then rank = rank + 10 end
                if not best or rank > bestRank then
                    best = { dn = dn, id = a.auraInstanceID, exp = Clean(a.expirationTime), count = Clean(a.applications) }
                    bestRank = rank
                end
            end
        end
        return best
    end

    -- ---------- 전투 중 표시: 게임 내장 AuraContainer (12.1+) ----------
    -- 전투 중에는 애드온이 디버프를 못 읽으므로, 자리와 모양만 미리 정해 두면 게임이 켜고 끔
    -- 표시 전용 부모는 전투 진입과 종료 시 게임의 상태 드라이버가 전환한다.
    local combatDisplay = CreateFrame("Frame", nil, UIParent)
    combatDisplay:SetAllPoints(UIParent)
    RegisterStateDriver(combatDisplay, "visibility", "[combat] show; hide")
    local ac = { {}, {} }   -- ac[줄][칸] = { box = 컨테이너, face = 디버프가 있을 때만 보이는 칸 }
    local useAC, acError = false, nil
    local function ACFilter(r)
        return DS().showAll and "HARMFUL" or "HARMFUL|RAID"   -- RAID = 내가 해제할 수 있는 디버프
    end
    local function ACFace(e, btn, r, i)
        local w, h, n = CellSize()
        e.face = btn
        btn:SetSize(w, h)
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", e.box, "TOPLEFT", 0, 0)
        pcall(btn.EnableMouse, btn, false)   -- 클릭은 아래의 시전 버튼이 받음
        local col = (r == 2) and MOVE_COLOR or COLORS.Magic
        local bd = btn:CreateTexture(nil, "BACKGROUND")
        bd:SetColorTexture(col[1], col[2], col[3], 1)
        e.icon = btn:CreateTexture(nil, "ARTWORK")
        e.icon:SetSize(n, n)
        e.icon:SetPoint("TOP", 0, -2)
        e.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        bd:SetPoint("TOPLEFT", e.icon, "TOPLEFT", -2, 2)
        bd:SetPoint("BOTTOMRIGHT", e.icon, "BOTTOMRIGHT", 2, -2)
        local bg = btn:CreateTexture(nil, "BORDER")
        bg:SetPoint("BOTTOMLEFT"); bg:SetPoint("BOTTOMRIGHT"); bg:SetHeight(18)
        bg:SetColorTexture(0, 0, 0, 0.85)
        e.name = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        e.name:SetPoint("BOTTOMLEFT", 3, 3); e.name:SetPoint("BOTTOMRIGHT", -3, 3)
        e.name:SetWordWrap(false)
        local textLayer = CreateFrame("Frame", nil, btn)
        textLayer:SetAllPoints(btn)
        textLayer:SetFrameLevel(btn:GetFrameLevel() + 5)
        textLayer:EnableMouse(false)
        local dur = textLayer:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        dur:SetPoint("TOPRIGHT", e.icon, "TOPRIGHT", -2, -2)
        local cnt = textLayer:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        cnt:SetPoint("BOTTOMRIGHT", e.icon, "BOTTOMRIGHT", -2, 2)
        pcall(btn.SetDurationText, btn, dur, {})
        pcall(btn.SetApplicationCount, btn, cnt, {})
    end
    local function ACBuild()
        local ok, err = pcall(function()
            for r = 1, 1 do   -- 해제 줄만. 이동 방해 줄은 게임 분류에 공포·기절이 섞여 있어 쓰지 않음
                for i, unit in ipairs(UNITS) do
                    local e = {}
                    e.box = CreateFrame("AuraContainer", nil, combatDisplay, "CustomAuraContainerTemplate")
                    ac[r][i] = e
                    e.box:SetFrameStrata("HIGH")
                    e.box:SetSize(CellSize())
                    e.box:SetPoint("TOP", UIParent, "TOP", 0, -250)
                    e.box:SetUnit(unit)
                    e.box:AddAuraSlot("hb", ACFilter(r), { initializeFrame = function(btn) ACFace(e, btn, r, i) end })
                    e.box:SetEnabled(true)
                end
            end
        end)
        useAC, acError = ok, (not ok) and tostring(err) or nil
        if not ok then
            for r = 1, 2 do for _, e in pairs(ac[r]) do pcall(e.box.Hide, e.box) end end
        end
    end
    -- 위치/크기/아이콘/이름 반영 (전투 밖에서만. 전투 중에는 게임이 잠금)
    local function ACRefresh()
        if not useAC or InCombatLockdown() then return end
        local w, h, n = CellSize()
        local ox, oy = Origin()
        for r = 1, NROW do
            for i, e in pairs(ac[r]) do
                pcall(function()
                    local x, y = CellPos(r, i, w, h)
                    e.box:SetSize(w, h)
                    e.box:ClearAllPoints()
                    e.box:SetPoint("TOPLEFT", UIParent, "TOP", ox + x, oy + y)
                    e.box:SetShown(rowOn[r] == true)
                    e.box:SetAuraSlotFilterString("hb", ACFilter(r))
                end)
                pcall(function()
                    e.face:SetSize(w, h)
                    e.icon:SetSize(n, n)
                    local tex = leftID[r] and C_Spell.GetSpellTexture(leftID[r])
                    if tex then e.icon:SetTexture(tex) end
                    e.name:SetText(NameOf(i))
                    ApplyNameColor(e.name, UNITS[i])
                end)
            end
        end
    end

    -- ---------- 칸 안 표시 ----------
    -- 쿨타임 그리기 + 자원 부족/쿨타임 중 어둡게 (칸 안의 내 스킬 아이콘)
    local function RefreshCell(c)
        local spell = leftID[c.row]
        if not spell then return end
        pcall(function()
            if c.cd then
                local cd = c.cd
                local okc = pcall(function()
                    if C_Spell.GetSpellCooldownDuration and cd.SetCooldownFromDurationObject then
                        local dur = C_Spell.GetSpellCooldownDuration(spell)
                        if dur then cd:SetCooldownFromDurationObject(dur); return end
                    end
                    local info = C_Spell.GetSpellCooldown(spell)
                    if info and not IsSecret(info.startTime) and not IsSecret(info.duration) then
                        cd:SetCooldown(info.startTime, info.duration)
                    end
                end)
                if not okc then cd:Clear() end
            end
            local dim = c.dim
            local onCd
            pcall(function()
                local info = C_Spell.GetSpellCooldown(spell)
                if info and not IsSecret(info.startTime) and not IsSecret(info.duration) then
                    onCd = (info.duration or 0) > 1.5
                end
            end)
            if onCd then dim:SetAlpha(0.55); return end
            if classFile == "WARLOCK" then dim:SetAlpha(0); return end   -- 소환수 주문은 사용 가능 신호가 없음
            local okb = pcall(function()
                local usable = C_Spell.IsSpellUsable(spell)
                if dim.SetAlphaFromBoolean then
                    dim:SetAlphaFromBoolean(usable, 0, 0.65)
                elseif not IsSecret(usable) then
                    dim:SetAlpha(usable and 0 or 0.65)
                else
                    dim:SetAlpha(0)
                end
            end)
            if not okb then dim:SetAlpha(0) end
        end)
    end
    local function RefreshAll()
        for r = 1, NROW do
            for _, c in pairs(cells[r]) do
                if c:IsShown() then RefreshCell(c) end
            end
        end
    end

    local function FillCell(c)
        pcall(function()
            c.name:SetText((UnitName(c.unit)))
            ApplyNameColor(c.name, c.unit)
        end)
        pcall(function()
            local id = leftID[c.row]
            local tex = id and C_Spell.GetSpellTexture(id)
            if tex then c.icon:SetTexture(tex) end
        end)
        RefreshCell(c)
    end

    -- 남은 시간 글자 (0.2초마다, 칸이 떠 있는 동안만)
    local function TickDuration()
        for r = 1, NROW do
            for _, c in pairs(cells[r]) do
                if c:IsShown() then
                    if c.durObj then
                        -- 비밀값은 계산하지 않고 그대로 글자에 넘김
                        pcall(function() c.dur:SetFormattedText("%.0f", c.durObj:GetRemainingDuration()) end)
                    elseif c.exp and c.exp > 0 then
                        local rem = c.exp - GetTime()
                        if rem < 0 then rem = 0 end
                        c.dur:SetText(rem >= 10 and string.format("%d", rem) or string.format("%.1f", rem))
                    else
                        c.dur:SetText("")
                    end
                end
            end
        end
    end

    -- 누르는 버튼: 전투 밖에서는 디버프가 있을 때만 존재. 전투 중에는 새로 띄울 수 없어 미리 띄워 둠
    local function Arm(r, i, hot)
        local b = btns[r][i]
        if not b or not rowOn[r] or InCombatLockdown() then return end
        -- 전투 중에는 보호 버튼을 재배치할 수 없어 고정된 파티 칸에 미리 준비한다.
        local cond = DS().combatClick ~= false and ("[combat,@" .. UNITS[i] .. ",exists] show; hide") or "hide"
        if b.cond ~= cond then
            b.cond = cond
            RegisterStateDriver(b, "visibility", cond)
        end
    end
    -- 한 칸 갱신: 디버프가 있으면 보이고, 없으면 숨김
    -- 내가 지금 속박인지 (공포·기절은 종류가 달라 제외됨). 게임이 값을 숨기면 false
    local function SelfRooted()
        local ok, res = pcall(function()
            for n = 1, (C_LossOfControl.GetActiveLossOfControlDataCount() or 0) do
                local d = C_LossOfControl.GetActiveLossOfControlData(n)
                if d and not IsSecret(d.locType) and d.locType == "ROOT" then return true end
            end
        end)
        return ok and res == true
    end
    -- 기절·공포는 자축/범욕으로 안 풀리므로 제외
    local function SelfStunned()
        local ok, res = pcall(function()
            for n = 1, (C_LossOfControl.GetActiveLossOfControlDataCount() or 0) do
                local d = C_LossOfControl.GetActiveLossOfControlData(n)
                local t = d and not IsSecret(d.locType) and d.locType
                if t == "STUN" or t == "STUN_MECHANIC" or t == "FEAR" or t == "FEAR_MECHANIC" or t == "CONFUSE" then return true end
            end
        end)
        return ok and res == true
    end
    -- 디버프 툴팁 문구로 판별: "snare"=속박·감속, "hard"=기절·공포 등, nil=알 수 없음
    local function TipKind(unit)
        local hard
        for n = 1, 40 do
            local ok, a = pcall(GetAura, unit, n, "HARMFUL")
            if not ok or not a then break end
            local t = TipText(unit, n)
            if t then
                if TextSnare(t) then return "snare" end
                local d = t:lower()
                for _, w in ipairs({ "공포", "기절", "행동 불", "혼란", "수면", "stun", "fear" }) do
                    if d:find(w, 1, true) then hard = "hard" end
                end
            end
        end
        return hard
    end
    local function UpdateCell(r, i)
        local c = cells[r][i]
        if not c then return end
        local info
        if rowOn[r] and not (useAC and r == 1) then
            -- 공개된 오라만 사용한다. 읽을 수 없는 값은 표시하지 않는다.
            local ok, found = pcall(FindAura, r, UNITS[i])
            if ok then info = found end
            -- 전투 중에는 디버프 ID가 숨겨지므로, 디버프가 있고 이동 속도가 줄었으면 이동 방해로 판단
            if r == 2 and not info then
                local u = UNITS[i]
                local okA, aura = pcall(GetAura, u, 1, "HARMFUL")
                if okA and aura then
                    local kind = TipKind(u)
                    if kind == "snare" or (kind ~= "hard" and Slowed(u) and not (u == "player" and SelfStunned())) then info = {} end
                end
            end
        end
        Arm(r, i, info ~= nil)
        if useAC and r == 1 then c:Hide() return end   -- 해제 줄 표시는 AuraContainer 가 담당
        if info then
            local col = (r == 2) and MOVE_COLOR or COLORS[info.dn or "None"] or COLORS.None
            c.bd:SetColorTexture(col[1], col[2], col[3], 1)
            c.exp = info.exp
            local n = info.count
            c.cnt:SetText((type(n) == "number" and n > 1) and tostring(n) or "")
            c.durObj = nil
            c.dur:SetText("")
            pcall(function() c.durObj = C_UnitAuras.GetAuraDuration(UNITS[i], info.id) end)
            pcall(function() c.cnt:SetText(C_UnitAuras.GetAuraApplicationDisplayCount(UNITS[i], info.id, 2, 999)) end)
            c.dur:SetAlpha(1)
            pcall(function() c.dur:SetAlphaFromBoolean(c.durObj:IsZero(), 0, 1) end)
            FillCell(c)
            c:Show()
            TickDuration()
        else
            c.exp, c.durObj = nil, nil
            c:Hide()
        end
    end
    local function ScanUnit(i)
        for r = 1, NROW do UpdateCell(r, i) end
    end
    local function ScanAll()
        for i = 1, N do ScanUnit(i) end
    end
    SGSX.DispelScan = ScanAll
    -- 속도는 디버프 신호보다 늦게 바뀔 수 있어 전투 중에는 이동 방해 줄을 다시 확인
    C_Timer.NewTicker(0.3, function()
        if built and rowOn[2] and InCombatLockdown() then
            for i = 1, N do UpdateCell(2, i) end
        end
    end)
    -- /hbd : 지금 내 디버프에서 게임이 어떤 정보를 알려주는지 확인 (문제 제보용)
    local function Show(v) if v == nil then return "없음" elseif IsSecret(v) then return "숨김" end return tostring(v) end
    SLASH_HANBAMDEBUFF1 = "/hbd"
    SlashCmdList["HANBAMDEBUFF"] = function()
        local ok, _, run = pcall(GetUnitSpeed, "player")
        Say("전투 " .. (InCombatLockdown() and "중" or "아님") .. " / 이동속도 " .. (ok and Show(run) or "오류")
            .. " / 자축·범욕 줄 " .. (rowOn[2] and "켜짐" or "꺼짐") .. " / 해제 줄 " .. (rowOn[1] and "켜짐" or "꺼짐"))
        Say("전투 중 표시 방식: " .. (useAC and "AuraContainer" or ("예전 방식" .. (acError and (" / 오류 " .. acError) or ""))))
        local any = false
        for i = 1, 40 do
            local a = GetAura("player", i, "HARMFUL")
            if not a then break end
            any = true
            Say("디버프" .. i .. " 번호 " .. Show(a.spellId) .. " / 유형 " .. Show(a.dispelName) .. " / 툴팁 " .. (TipText("player", i) or "못 읽음"))
        end
        if not any then Say("걸린 디버프 없음") end
    end
    local function UpdateAllNames()
        ACRefresh()
        for r = 1, NROW do
            for _, c in pairs(cells[r]) do FillCell(c) end
            for i, pc in ipairs(pcells[r]) do
                pc.name:SetText(NameOf(i))
                ApplyNameColor(pc.name, UNITS[i])
            end
        end
    end

    -- 위치/크기 반영 (전투 밖에서만). 모든 칸을 화면(UIParent) 기준으로 직접 붙임
    Place = function()
        if not built or InCombatLockdown() then return end
        local w, h, n = CellSize()
        local ox, oy, tw = Origin()
        local th = DS().vertical and (N * h + (N - 1) * GAP) or (NROW * h + (NROW - 1) * GAP)
        preview:SetSize(tw, th)
        preview:ClearAllPoints()
        preview:SetPoint("TOPLEFT", UIParent, "TOP", ox, oy)
        for r = 1, NROW do
            for i = 1, N do
                local x, y = CellPos(r, i, w, h)
                local b = btns[r][i]
                b:SetSize(w, h)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", UIParent, "TOP", ox + x, oy + y)
                local c = cells[r][i]
                c:SetSize(w, h)
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", UIParent, "TOP", ox + x, oy + y)
                c.icon:SetSize(n, n)
                local pc = pcells[r][i]
                pc:SetSize(w, h)
                pc:ClearAllPoints()
                pc:SetPoint("TOPLEFT", preview, "TOPLEFT", x, y)
                pc.icon:SetSize(n, n)
            end
        end
    end

    -- 클릭 스킬: 1줄 좌클릭=배운 해제 스킬, 우클릭·휠클릭=지정한 스킬 / 2줄 좌클릭=이동 방해 풀기
    local function UpdateSpells()
        if not built or InCombatLockdown() then return end
        for r = 1, NROW do
            leftID[r] = PickSpell(r)
            local ln = leftID[r] and C_Spell.GetSpellName(leftID[r])
            local tex = leftID[r] and C_Spell.GetSpellTexture(leftID[r])
            for _, b in ipairs(btns[r]) do
                b:SetAttribute("spell1", ln)
                SGSX.PassRight(b, r == 1 and DS().right ~= nil and DS().right ~= "")
                b:SetAttribute("spell2", r == 1 and DS().right or nil)
                b:SetAttribute("spell3", r == 1 and DS().middle or nil)
            end
            for _, pc in ipairs(pcells[r]) do
                if tex then pc.icon:SetTexture(tex) end
            end
        end
        UpdateAllNames()
    end

    local SAMPLE = {   -- 테스트 모드용 가짜 알림: 종류, 남은 시간, 중첩
        { "Magic", "12", "" }, { "Curse", "6.5", "2" }, { "Disease", "18", "" },
        { "Poison", "3.2", "5" }, { "Magic", "9", "" },
    }

    -- 칸 하나 그리기 (실제 칸과 테스트 칸이 같은 모양). 반환: 칸, 테두리, 아이콘, 쿨타임, 어둡게, 이름, 시간, 중첩
    local function DrawCell(c, n)
        local bd = c:CreateTexture(nil, "BACKGROUND")
        bd:SetColorTexture(1, 1, 1, 1)
        local icon = c:CreateTexture(nil, "ARTWORK")
        icon:SetSize(n, n)
        icon:SetPoint("TOP", 0, -2)
        icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        bd:SetPoint("TOPLEFT", icon, "TOPLEFT", -2, 2)
        bd:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 2, -2)
        local dim = c:CreateTexture(nil, "OVERLAY")
        dim:SetAllPoints(icon)
        dim:SetColorTexture(0, 0, 0, 1)
        dim:SetAlpha(0)
        local cd
        pcall(function()
            cd = CreateFrame("Cooldown", nil, c, "CooldownFrameTemplate")
            cd:SetAllPoints(icon)
            cd:EnableMouse(false)
        end)
        local bg = c:CreateTexture(nil, "BORDER")
        bg:SetPoint("BOTTOMLEFT"); bg:SetPoint("BOTTOMRIGHT"); bg:SetHeight(18)
        bg:SetColorTexture(0, 0, 0, 0.85)
        local nm = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        nm:SetPoint("BOTTOMLEFT", 3, 3); nm:SetPoint("BOTTOMRIGHT", -3, 3)
        nm:SetWordWrap(false)
        -- 쿨다운 프레임 위에 남은 시간과 중첩을 표시한다.
        local textLayer = CreateFrame("Frame", nil, c)
        textLayer:SetAllPoints(c)
        textLayer:SetFrameLevel(c:GetFrameLevel() + 5)
        textLayer:EnableMouse(false)
        local dur = textLayer:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        dur:SetPoint("TOPRIGHT", icon, "TOPRIGHT", -2, -2)
        local cnt = textLayer:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        cnt:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -2, 2)
        cnt:SetTextColor(1, 0.9, 0.3)
        local numFont = select(1, GameFontNormal:GetFont())
        dur:SetFont(numFont, 16, "OUTLINE")
        cnt:SetFont(numFont, 16, "OUTLINE")
        c.bd, c.icon, c.cd, c.dim, c.name, c.dur, c.cnt = bd, icon, cd, dim, nm, dur, cnt
    end

    local function Build()
        if built then return true end
        if InCombatLockdown() then return false end
        local sid = PickSpell(1) or PickSpell(2)
        if not sid then return false end
        local info = C_Spell.GetSpellInfo(sid)
        if not info then return false end
        local font = select(1, GameFontNormal:GetFont())
        local _, _, n = CellSize()

        -- 테스트 모드: 디버프가 없어도 알림 칸 모양/크기를 미리 봄
        preview = CreateFrame("Frame", nil, UIParent)
        preview:SetFrameStrata("DIALOG")
        preview:SetSize(100, 40)
        preview:SetPoint("TOP", UIParent, "TOP", 0, -250)
        preview:Hide()
        local title = preview:CreateFontString(nil, "OVERLAY")
        title:SetFont(font, 12, "OUTLINE"); title:SetTextColor(0.95, 0.68, 0.20)
        title:SetPoint("BOTTOMLEFT", preview, "TOPLEFT", 0, 6)
        title:SetText("해제 알림 테스트 (Shift+좌클릭 드래그로 이동)")
        local done = CreateFrame("Button", nil, preview)
        done:SetSize(44, 18)
        done:SetPoint("BOTTOMLEFT", title, "TOPLEFT", 0, 4)
        local dbg = done:CreateTexture(nil, "BACKGROUND"); dbg:SetAllPoints(); dbg:SetColorTexture(0.16, 0.17, 0.19, 1)
        local dhl = done:CreateTexture(nil, "HIGHLIGHT"); dhl:SetAllPoints(); dhl:SetColorTexture(0.95, 0.68, 0.20, 0.25)
        local dfs = done:CreateFontString(nil, "OVERLAY")
        dfs:SetFont(font, 11, ""); dfs:SetPoint("CENTER"); dfs:SetText("완료")
        done:SetScript("OnClick", function() SGSX.DispelPreview(false) end)
        for r = 1, NROW do
            for i = 1, N do
                local pc = CreateFrame("Frame", nil, preview)
                DrawCell(pc, n)
                local col = (r == 2) and MOVE_COLOR or COLORS[SAMPLE[i][1]]
                pc.bd:SetColorTexture(col[1], col[2], col[3], 1)
                pc.icon:SetTexture(info.iconID)
                pc.dur:SetText(SAMPLE[i][2])
                pc.cnt:SetText(SAMPLE[i][3])
                pc:EnableMouse(true)   -- 테스트 모드에서 Shift+좌클릭으로 끌어 이동
                pc:RegisterForDrag("LeftButton")
                pc:SetScript("OnDragStart", DragStart)
                pc:SetScript("OnDragStop", DragStop)
                pcells[r][i] = pc
            end
        end

        for r = 1, NROW do
            for i, unit in ipairs(UNITS) do
                -- 클릭을 받는 보이지 않는 시전 버튼 (칸 전체 크기, 칸 뒤)
                local b = CreateFrame("Button", "HanbamDispelBtn" .. r .. "_" .. i, UIParent, "SecureActionButtonTemplate")
                b:SetFrameStrata("HIGH")
                b:SetFrameLevel(50)
                b:RegisterForClicks("AnyUp", "AnyDown")
                b:SetAttribute("unit", unit)
                b:SetAttribute("type1", "spell")
                b:SetAttribute("type2", "spell")
                b:SetAttribute("type3", "spell")
                b:SetAttribute("shift-type1", "")   -- Shift+좌클릭은 이동 전용
                b:RegisterForDrag("LeftButton")
                b:SetScript("OnDragStart", DragStart)
                b:SetScript("OnDragStop", DragStop)
                b:Hide()
                btns[r][i] = b
                -- 화면에 보이는 알림 칸 (일반 창: 전투 중에도 보이고 숨기기 가능, 클릭은 통과)
                local c = CreateFrame("Frame", nil, combatDisplay)
                c:SetFrameStrata("HIGH")
                c:EnableMouse(false)
                DrawCell(c, n)
                c.unit, c.row = unit, r
                c:Hide()
                cells[r][i] = c
            end
        end
        ACBuild()
        built = true
        Place()
        UpdateSpells()
        return true
    end

    local ev = CreateFrame("Frame")
    local EVENTS = { "SPELLS_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE", "UNIT_NAME_UPDATE",
        "UNIT_AURA", "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_USABLE" }
    ev:SetScript("OnEvent", function(self, event, unit)
        if event == "UNIT_AURA" then
            local i = UNITIDX[unit]
            if i then ScanUnit(i) end
        elseif event == "PLAYER_REGEN_DISABLED" then
            ScanAll()
            C_Timer.After(0, ScanAll)
        elseif event == "PLAYER_REGEN_ENABLED" then
            if pending then SGSX.DispelApply() else UpdateSpells(); ScanAll() end
        elseif event == "SPELLS_CHANGED" or event == "UNIT_PET" then
            SGSX.DispelApply()
        elseif event == "UNIT_NAME_UPDATE" then
            if UNITIDX[unit] then UpdateAllNames() end
        elseif event == "GROUP_ROSTER_UPDATE" then
            UpdateAllNames()
            ScanAll()
        else   -- 쿨타임/자원 변화
            RefreshAll()
        end
    end)
    local tk = CreateFrame("Frame")   -- 남은 시간 글자 갱신 (켜 둔 동안만)
    local acc = 0
    tk:SetScript("OnUpdate", function(_, el)
        acc = acc + el
        if acc < 0.2 then return end
        acc = 0
        TickDuration()
    end)
    tk:Hide()

    -- 설정(켜기/끄기)과 배운 스킬을 반영
    function SGSX.DispelApply()
        if not list then return end
        -- 기존 설정에서도 요청된 전투 클릭을 한 번 활성화한다.
        if not DS().combatClickMigrated then
            DS().combatClick = true
            DS().combatClickMigrated = true
        end
        local on = { DS().enabled ~= false, (rowSpells[2] and DS().moveEnabled ~= false) or false }
        local any = on[1] or on[2]
        if not any and not built then return end
        if InCombatLockdown() then
            pending = true
            ev:RegisterEvent("PLAYER_REGEN_ENABLED")
            return
        end
        pending = false
        if any and not built and not Build() then
            tries = tries + 1
            if tries <= 5 then C_Timer.After(2, function() pcall(SGSX.DispelApply) end) end
            return
        end
        if not built then return end
        Place()
        UpdateSpells()
        for r = 1, NROW do
            local sid = on[r] and leftID[r] or nil
            rowOn[r] = sid ~= nil
            for i, unit in ipairs(UNITS) do
                local b = btns[r][i]
                if sid then
                    Arm(r, i, false)
                else
                    UnregisterStateDriver(b, "visibility")
                    b.cond = nil
                    b:Hide()
                end
            end
        end
        if any then
            for _, e in ipairs(EVENTS) do pcall(ev.RegisterEvent, ev, e) end
            pcall(ev.RegisterUnitEvent, ev, "UNIT_POWER_UPDATE", "player")
            pcall(ev.RegisterUnitEvent, ev, "UNIT_PET", "player")
            tk:Show()
        else
            for _, e in ipairs(EVENTS) do pcall(ev.UnregisterEvent, ev, e) end
            pcall(ev.UnregisterEvent, ev, "UNIT_POWER_UPDATE")
            pcall(ev.UnregisterEvent, ev, "UNIT_PET")
            tk:Hide()
        end
        ACRefresh()
        ScanAll()
    end

    -- 설정창 슬라이더 등에서 크기·배치를 바꿨을 때
    function SGSX.DispelPlace()
        if not built then return end
        if not InCombatLockdown() then
            local _, _, n = CellSize()
            for r = 1, NROW do
                for i = 1, N do cells[r][i].icon:SetSize(n, n) end
            end
        end
        Place()
        UpdateAllNames()
        ScanAll()
    end

    function SGSX.DispelPreview(on)
        if not list then Say("이 직업은 해제 스킬이 없어서 쓸 수 없습니다.") return end
        if InCombatLockdown() then Say("전투 중에는 위치를 옮길 수 없습니다.") return end
        if not (PickSpell(1) or PickSpell(2)) then Say("배운 해제 스킬을 찾지 못했습니다. (/hb dispel debug)") return end
        if not Build() then Say("스킬 정보를 아직 못 불러왔습니다. 잠시 뒤 다시 시도하세요.") return end
        if on == nil then on = not previewOn end
        previewOn = on and true or false
        Place()
        UpdateAllNames()
        preview:SetShown(previewOn)
        if previewOn then Say("테스트 모드: Shift+좌클릭으로 끌어서 옮기고, 끝나면 [완료]를 누르세요.") end
    end

    function SGSX.DispelResetPos()
        if not list then return end
        if InCombatLockdown() then Say("전투 중에는 위치를 옮길 수 없습니다.") return end
        DS().x, DS().y = nil, nil
        Place()
        Say("해제 아이콘 위치를 처음으로 되돌렸습니다.")
    end

    -- 설정 전체 초기화 (창이 화면 밖으로 갔을 때도 이걸로 되돌림). 켜짐/꺼짐은 그대로 둠
    function SGSX.DispelResetAll()
        if not list then return end
        if InCombatLockdown() then Say("전투 중에는 초기화할 수 없습니다.") return end
        local d = DS()
        d.x, d.y, d.icon, d.vertical, d.classColor, d.right, d.middle, d.showAll = nil, nil, nil, nil, nil, nil, nil, nil
        if built then SGSX.DispelApply(); SGSX.DispelPlace() end
        Say("해제 아이콘 설정을 모두 처음으로 되돌렸습니다.")
    end

    -- 우클릭/휠클릭에 쓸 스킬 지정 (이름 또는 번호). 비우면 해제
    function SGSX.DispelSetSpell(which, text)
        if not list then return false end
        text = (text or ""):match("^%s*(.-)%s*$")
        local label = (which == "right") and "우클릭" or "휠클릭"
        if text == "" or text == "없음" or text == "끄기" or text:lower() == "clear" then
            DS()[which] = nil
            UpdateSpells()
            Say(label .. " 스킬: 없음")
            return true
        end
        local info = C_Spell.GetSpellInfo(tonumber(text) or text)
        if not info then
            Say(label .. " 스킬을 찾지 못했습니다: " .. text .. " (정확한 이름이나 스킬 번호를 넣어 주세요)")
            return false
        end
        DS()[which] = info.name
        UpdateSpells()
        local known = IsKnown(info.spellID) or IsPlayerSpell(info.spellID)
        Say(label .. " 스킬: " .. info.name .. (known and "" or "  (아직 배우지 않은 스킬일 수 있어요)"))
        return true
    end

    -- 진단: 이 클라이언트에서 디버프를 읽을 수 있는지
    local function Diag(unit)
        local total, disp, sec = 0, 0, 0
        for i = 1, 40 do
            local a = GetAura(unit, i, "HARMFUL")
            if not a then break end
            total = total + 1
            if IsSecret(a.dispelName) then sec = sec + 1 end
        end
        for i = 1, 40 do
            if not GetAura(unit, i, FILTER_DISPEL) then break end
            disp = disp + 1
        end
        return total, disp, sec
    end

    -- 명령어: /hb dispel [on|off|move on|move off|all|reset|resetall|right 스킬|middle 스킬|debug]
    local prevSlash = SGSX.Slash
    function SGSX.Slash(cmd, arg)
        if cmd == "dispel" or cmd == "해제" then
            local a, rest = (arg or ""):match("^%s*(%S*)%s*(.-)%s*$")
            a = (a or ""):lower()
            if a == "on" or a == "켜기" then
                DS().enabled = true; SGSX.DispelApply(); Say("해제 아이콘 켜짐")
            elseif a == "off" or a == "끄기" then
                DS().enabled = false; SGSX.DispelApply(); Say("해제 아이콘 꺼짐")
            elseif a == "all" or a == "전체" then
                local v = rest:lower()
                DS().showAll = not (v == "off" or v == "끄기")
                SGSX.DispelApply()
                Say("모든 디버프 알림 " .. (DS().showAll and "켜짐 (종류 상관없이 모든 디버프)" or "꺼짐 (풀 수 있는 것만)"))
            elseif a == "move" or a == "이동" then
                if not rowSpells[2] then
                    Say("이 직업은 이동 방해를 푸는 스킬(자유의 축복·범의 욕망)이 없습니다.")
                else
                    local v = rest:lower()
                    DS().moveEnabled = not (v == "off" or v == "끄기")
                    SGSX.DispelApply()
                    Say("이동 방해 알림 " .. (DS().moveEnabled and "켜짐" or "꺼짐"))
                end
            elseif a == "reset" or a == "초기화" then
                SGSX.DispelResetPos()
            elseif a == "resetall" or a == "전체초기화" then
                SGSX.DispelResetAll()
            elseif a == "right" or a == "우클릭" then
                SGSX.DispelSetSpell("right", rest)
            elseif a == "middle" or a == "휠클릭" then
                SGSX.DispelSetSpell("middle", rest)
            elseif a == "debug" then
                local build = select(4, GetBuildInfo())
                Say(("클라이언트=%s 디버프읽기방식=%s 직업=%s 해제스킬=%s 이동스킬=%s"):format(tostring(build),
                    HAS_C and "C_UnitAuras" or (UnitAura and "UnitAura" or "없음"), tostring(classFile),
                    tostring(PickSpell(1)), tostring(PickSpell(2))))
                Say(("해제켜짐=%s 이동켜짐=%s 모든디버프=%s 만들어짐=%s 우클릭=%s 휠클릭=%s"):format(tostring(DS().enabled ~= false),
                    tostring(DS().moveEnabled ~= false), tostring(DS().showAll == true), tostring(built),
                    tostring(DS().right), tostring(DS().middle)))
                for i, u in ipairs(UNITS) do
                    if UnitExists(u) then
                        local t, d, s = Diag(u)
                        Say(("%s: 디버프 %d개 / 풀 수 있는 것 %d개 / 가려진 값 %d개"):format(u, t, d, s))
                    end
                end
                for r = 1, NROW do
                    for i = 1, N do
                        local c, b = cells[r][i], btns[r][i]
                        if c then
                            Say(("[%s]칸%d 칸보임=%s 버튼보임=%s"):format(ROWNAME[r], i, tostring(c:IsShown()), tostring(b:IsShown())))
                        end
                    end
                end
            else
                SGSX.DispelPreview()
            end
            return true
        end
        if prevSlash then return prevSlash(cmd, arg) end
        return false
    end

    local boot = CreateFrame("Frame")
    boot:RegisterEvent("PLAYER_LOGIN")
    boot:SetScript("OnEvent", function(self)
        self:UnregisterAllEvents()
        C_Timer.After(2, function() pcall(SGSX.DispelApply) end)
    end)
end)()

-- ===== 가방 장비에 아이템 레벨 표시 =====
do
    local labels = setmetatable({}, { __mode = "k" })
    local function Enabled() return not (SpecGearSwapDB and SpecGearSwapDB.bagIlvl == false) end
    local function Paint(btn)
        local fs = labels[btn]
        if fs then fs:Hide() end
        if not Enabled() or not btn.GetBagID then return end
        local info = C_Container.GetContainerItemInfo(btn:GetBagID(), btn:GetID())
        local link = info and info.hyperlink
        if not link then return end
        local _, _, _, equipLoc, _, classID = C_Item.GetItemInfoInstant(link)
        if (classID ~= 2 and classID ~= 4) or equipLoc == "INVTYPE_BODY" or equipLoc == "INVTYPE_TABARD" then return end
        local level = (C_Item.GetDetailedItemLevelInfo or GetDetailedItemLevelInfo)(link)
        if not level or level <= 1 then return end
        if not fs then
            fs = btn:CreateFontString(nil, "OVERLAY")
            fs:SetFont(select(1, GameFontNormal:GetFont()), 13, "OUTLINE")
            fs:SetPoint("BOTTOM", 0, 2)
            labels[btn] = fs
        end
        local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info.quality or 1]
        if c then fs:SetTextColor(c.r, c.g, c.b) else fs:SetTextColor(1, 1, 1) end
        fs:SetText(level)
        fs:Show()
    end
    local function PaintFrame(f)
        if f.EnumerateValidItems then
            for _, btn in f:EnumerateValidItems() do Paint(btn) end
        end
    end
    local frames = {}
    if ContainerFrameCombinedBags then frames[#frames + 1] = ContainerFrameCombinedBags end
    for i = 1, 13 do
        local f = _G["ContainerFrame" .. i]
        if f then frames[#frames + 1] = f end
    end
    for _, f in ipairs(frames) do
        if f.UpdateItems then hooksecurefunc(f, "UpdateItems", PaintFrame) end
    end
    function SGSX.BagIlvlApply()
        for _, f in ipairs(frames) do
            if f:IsShown() then PaintFrame(f) end
        end
    end
    local queued = false
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("BAG_UPDATE_DELAYED")
    ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    ev:SetScript("OnEvent", function()
        if queued then return end
        queued = true
        C_Timer.After(0.2, function() queued = false; SGSX.BagIlvlApply() end)
    end)
end

-- 마우스 아래에서 클릭을 잡고 있는 프레임 이름 확인
SLASH_HANBAMMOUSE1 = "/hbm"
SlashCmdList["HANBAMMOUSE"] = function()
    local list = GetMouseFoci and GetMouseFoci() or { GetMouseFocus and GetMouseFocus() }
    local f = list[1]
    local name = f and ((f.GetDebugName and f:GetDebugName()) or (f.GetName and f:GetName()))
    print("|cffffd100한밤나는한방|r 마우스 아래: " .. tostring(name or "없음"))
end

-- ===== 파티 구성 카드 =====
do
    local W, ROW_H, HEAD_H = 400, 50, 82
    local GOLD = { 1, 0.82, 0.30 }
    local ROLE = { TANK = { "탱커", 0.25, 0.48, 0.85, 1 }, HEALER = { "힐러", 0.22, 0.62, 0.35, 2 }, DAMAGER = { "딜러", 0.72, 0.27, 0.24, 3 } }
    local NONE = { "미정", 0.35, 0.35, 0.38, 4 }
    local card, rows, last = nil, {}, nil

    local function Rect(p, layer, r, g, b, a)
        local t = p:CreateTexture(nil, layer)
        t:SetColorTexture(r, g, b, a or 1)
        return t
    end
    local function Text(p, size, r, g, b, outline)
        local f = p:CreateFontString(nil, "OVERLAY")
        f:SetFont(SGSX.fontPath, size, outline and "OUTLINE" or "")
        f:SetTextColor(r, g, b)
        f:SetJustifyH("LEFT")
        return f
    end

    local function Build()
        local f = CreateFrame("Frame", "HanbamPartyCard", UIParent)
        f:SetSize(W, HEAD_H)
        f:SetFrameStrata("HIGH"); f:SetClampedToScreen(true)
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        SGSX.PassRight(f)
        local pos = SGSX.DB().partyCardPos
        if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
        else f:SetPoint("LEFT", UIParent, "LEFT", 40, 80) end
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", function(self)
            self:StopMovingOrSizing()
            local pt, _, rp, x, y = self:GetPoint()
            SGSX.DB().partyCardPos = { pt, rp, x, y }
        end)
        Rect(f, "BACKGROUND", 0.07, 0.065, 0.06, 0.96):SetAllPoints()
        for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
            local e = Rect(f, "BORDER", GOLD[1], GOLD[2], GOLD[3], 0.55)
            e:SetPoint(side[1]); e:SetPoint(side[2]); e:SetSize(1, 1)
        end
        local head = Rect(f, "BORDER", 0.15, 0.12, 0.08, 1)
        head:SetPoint("TOPLEFT", 1, -1); head:SetPoint("TOPRIGHT", -1, -1); head:SetHeight(HEAD_H - 8)
        local title = Text(f, 17, GOLD[1], GOLD[2], GOLD[3], true)
        title:SetPoint("TOPLEFT", 14, -11); title:SetText("파티 구성")
        f.counts = Text(f, 12, 0.78, 0.78, 0.8); f.counts:SetPoint("TOPLEFT", 14, -36)
        f.sub = Text(f, 11, 0.55, 0.56, 0.6); f.sub:SetPoint("TOPLEFT", 14, -55)
        f.avgLabel = Text(f, 11, 0.6, 0.6, 0.65); f.avgLabel:SetPoint("TOPRIGHT", -38, -14); f.avgLabel:SetText("평균 아이템 레벨")
        f.avg = Text(f, 26, GOLD[1], GOLD[2], GOLD[3], true); f.avg:SetPoint("TOPRIGHT", -38, -32)
        local close = CreateFrame("Button", nil, f)
        close:SetSize(24, 24); close:SetPoint("TOPRIGHT", -6, -6)
        local x = Text(close, 14, 0.75, 0.75, 0.75); x:SetPoint("CENTER"); x:SetText("X")
        close:SetScript("OnClick", function() f:Hide() end)
        f.life = Rect(f, "ARTWORK", GOLD[1], GOLD[2], GOLD[3], 0.8)
        f.life:SetPoint("BOTTOMLEFT", 1, 1); f.life:SetHeight(2)
        -- 20초 뒤 사라짐. 마우스를 올려 두면 멈춤
        f:SetScript("OnUpdate", function(self, dt)
            if not self:IsMouseOver() then self.left = (self.left or 20) - dt end
            if self.left <= 0 then self:Hide(); return end
            self:SetAlpha(math.min(1, self.left))
            self.life:SetWidth(math.max(1, (W - 2) * self.left / 20))
        end)
        f:RegisterEvent("PLAYER_REGEN_DISABLED")
        f:SetScript("OnEvent", function(self) self:Hide() end)
        f:Hide()
        return f
    end

    local function Row(i)
        local r = CreateFrame("Frame", nil, card)
        r:SetSize(W - 16, ROW_H - 4)
        r:SetPoint("TOPLEFT", 8, -(HEAD_H + (i - 1) * ROW_H))
        Rect(r, "BACKGROUND", 1, 0.95, 0.85, 0.05):SetAllPoints()
        r.bar = Rect(r, "BORDER", 1, 1, 1, 1)
        r.bar:SetPoint("TOPLEFT"); r.bar:SetPoint("BOTTOMLEFT"); r.bar:SetWidth(4)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(34, 34); r.icon:SetPoint("LEFT", 12, 0)
        r.name = Text(r, 14, 1, 1, 1, true); r.name:SetPoint("TOPLEFT", 56, -7)
        r.spec = Text(r, 11, 0.65, 0.66, 0.7); r.spec:SetPoint("TOPLEFT", 56, -28)
        r.badge = Rect(r, "ARTWORK", 0.4, 0.4, 0.4, 1)
        r.badge:SetSize(40, 18); r.badge:SetPoint("RIGHT", -92, 0)
        r.role = Text(r, 11, 1, 1, 1); r.role:SetPoint("CENTER", r.badge, "CENTER")
        r.ilvl = Text(r, 18, 1, 1, 1, true); r.ilvl:SetPoint("TOPRIGHT", -10, -5); r.ilvl:SetJustifyH("RIGHT")
        r.diff = Text(r, 11, 0.6, 0.6, 0.6); r.diff:SetPoint("TOPRIGHT", -10, -28); r.diff:SetJustifyH("RIGHT")
        rows[i] = r
        return r
    end

    function SGSX.ShowPartyCard(list)
        if not card then card = Build() end
        last = list
        table.sort(list, function(a, b)
            local x, y = (ROLE[a.role] or NONE)[5], (ROLE[b.role] or NONE)[5]
            if x ~= y then return x < y end
            return (a.ilvl or 0) > (b.ilvl or 0)
        end)
        local _, myIlvl = GetAverageItemLevel()
        local n = { TANK = 0, HEALER = 0, DAMAGER = 0 }
        local sum, cnt, waiting = 0, 0, 0
        for i, e in ipairs(list) do
            local r = rows[i] or Row(i)
            local role = ROLE[e.role] or NONE
            if n[e.role] then n[e.role] = n[e.role] + 1 end
            local c = e.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.class]
            local cr, cg, cb = 0.8, 0.8, 0.8
            if c then cr, cg, cb = c.r, c.g, c.b end
            r.bar:SetColorTexture(cr, cg, cb, 1)
            local tc = e.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[e.class]
            -- 전문화 아이콘 우선, 아직 모르거나 표시에 실패하면 직업 아이콘
            if e.icon and r.icon:SetTexture(e.icon) ~= false then
                r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            elseif tc then
                r.icon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
                r.icon:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
            else
                r.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
                r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            end
            r.name:SetTextColor(cr, cg, cb)
            r.name:SetText((e.name or "?") .. (e.me and "  |cff999999(나)|r" or ""))
            local className = e.class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[e.class] or ""
            if e.done then r.spec:SetText((e.spec and (e.spec .. " ") or "") .. className)
            else r.spec:SetText(className .. "  ·  확인 중…") end
            r.badge:SetColorTexture(role[2], role[3], role[4], 0.9)
            r.role:SetText(role[1])
            r.ilvl:SetText(e.ilvl and ("%.1f"):format(e.ilvl) or "-")
            local diff = ""
            if e.ilvl then
                sum, cnt = sum + e.ilvl, cnt + 1
                local d = (not e.me and type(myIlvl) == "number" and myIlvl > 0) and (e.ilvl - myIlvl) or nil
                if d and math.abs(d) >= 0.5 then
                    diff = (d > 0 and "|cff59c76b▲ " or "|cffe0605a▼ ") .. ("%.1f|r"):format(math.abs(d))
                elseif d then diff = "나와 비슷"
                end
            end
            r.diff:SetText(diff)
            if not e.done then waiting = waiting + 1 end
            r:Show()
        end
        for i = #list + 1, #rows do rows[i]:Hide() end
        card.counts:SetText(("|cff6c9be8탱커 %d|r    |cff59c76b힐러 %d|r    |cffe0776f딜러 %d|r"):format(n.TANK, n.HEALER, n.DAMAGER))
        card.sub:SetText(waiting > 0 and (waiting .. "명은 아직 확인 중이에요") or (#list .. "명 확인 완료"))
        card.avg:SetText(cnt > 0 and ("%.1f"):format(sum / cnt) or "-")
        card:SetHeight(HEAD_H + #list * ROW_H + 6)
        card.left = 20
        card:SetAlpha(1)
        card:Show()
    end

    function SGSX.PartyCardPreview()
        local _, class = UnitClass("player")
        local _, eq = GetAverageItemLevel()
        SGSX.ShowPartyCard({
            { name = UnitName("player"), class = class, role = "DAMAGER", ilvl = eq, me = true, done = true },
            { name = "예시탱커", class = "WARRIOR", spec = "방어", role = "TANK", ilvl = (eq or 600) + 6, done = true },
            { name = "예시힐러", class = "PRIEST", spec = "신성", role = "HEALER", ilvl = (eq or 600) - 4, done = true },
            { name = "예시법사", class = "MAGE", spec = "냉기", role = "DAMAGER", ilvl = eq, done = true },
            { name = "예시사냥꾼", class = "HUNTER", role = "DAMAGER", done = false },
        })
    end

    SLASH_HANBAMPARTY1 = "/hbp"
    SlashCmdList["HANBAMPARTY"] = function()
        if last and IsInGroup() then SGSX.ShowPartyCard(last) else SGSX.PartyCardPreview() end
    end
end

-- ===== 업데이트 안내 =====
-- 새 버전을 낼 때: TOC 의 Version 을 올리고 아래 내용을 바꾸면 접속 때 한 번 팝업됨
SGSX.VERSION = "2.4.9" -- TOC 의 Version 과 같이 올릴 것
SGSX.NOTES = [[
- 경매장 자동 시세 읽기 수정 (연 뒤 3초 후 시작, 하루 차단 해제)
- 화면 위쪽에 시세 읽기 진행률 막대 표시
]]
SGSX.URL = "https://github.com/tunup001-bot/hb/releases/latest"

function SGSX.InitUpdateNotice()
    local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local version = SGSX.VERSION or getMeta("HanbamNaneunHanbang", "Version")
    local frame

    local function Show()
        if not frame then
            frame = CreateFrame("Frame", nil, UIParent, "BasicFrameTemplateWithInset")
            frame:SetSize(420, 260)
            frame:SetPoint("CENTER")
            frame:SetFrameStrata("DIALOG")
            local title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            title:SetPoint("TOP", 0, -5)
            title:SetText("한밤나는한방 " .. version .. " 업데이트")
            local body = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            body:SetPoint("TOPLEFT", 16, -36)
            body:SetPoint("TOPRIGHT", -16, -36)
            body:SetJustifyH("LEFT")
            body:SetSpacing(5)
            body:SetText(SGSX.NOTES)
        end
        frame:Show()
    end
    SLASH_HANBAMNEW1 = "/hbnew"
    SlashCmdList["HANBAMNEW"] = Show

    -- 버전 비교용 숫자 (2.3.0 -> 2003000)
    local function Num(v)
        local a, b, c = tostring(v):match("^(%d+)%.(%d+)%.(%d+)$")
        return a and (a * 1000000 + b * 1000 + c) or 0
    end
    local PREFIX, lastSent, told = "HBVER", 0, false
    C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
    local function Send()
        if GetTime() - lastSent < 30 then return end
        lastSent = GetTime()
        if IsInGuild() then pcall(C_ChatInfo.SendAddonMessage, PREFIX, version, "GUILD") end
        if IsInGroup(LE_PARTY_CATEGORY_HOME) then pcall(C_ChatInfo.SendAddonMessage, PREFIX, version, "PARTY") end
    end

    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_LOGIN")
    ev:RegisterEvent("GROUP_ROSTER_UPDATE")
    ev:RegisterEvent("CHAT_MSG_ADDON")
    ev:SetScript("OnEvent", function(_, event, prefix, msg)
        if event == "PLAYER_LOGIN" then
            C_Timer.After(5, function()
                HanbamAccountDB = HanbamAccountDB or {}
                if HanbamAccountDB.seenVersion ~= version then
                    HanbamAccountDB.seenVersion = version
                    Show()
                end
                Send()
            end)
        elseif event == "GROUP_ROSTER_UPDATE" then
            Send()
        elseif not told and not (issecretvalue and (issecretvalue(prefix) or issecretvalue(msg)))
            and prefix == PREFIX and Num(msg) > Num(version) then
            told = true
            print("|cff00ff00[한밤나는한방]|r 새 버전 " .. msg .. " 이 있습니다. 게임 종료 후 업데이트하세요: " .. SGSX.URL)
        end
    end)
end
SGSX.InitUpdateNotice()
