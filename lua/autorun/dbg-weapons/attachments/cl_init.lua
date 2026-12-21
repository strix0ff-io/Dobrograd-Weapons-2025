local attachments = dbgWeapons.attachments
local menuKey = CreateClientConVar('cl_dbg_key_attachments', tostring(KEY_J), true, false)
local positionCookie = 'dbgWeapons.attachments.position'
local menu

local palette = {
    frame = Color(35, 29, 39, 247), edge = Color(202, 181, 200, 130), panel = Color(25, 21, 29, 185),
    row = Color(255, 241, 250, 12), hover = Color(255, 241, 250, 22), selected = Color(94, 76, 95, 245),
    text = Color(255, 252, 254), muted = Color(198, 187, 201), line = Color(255, 255, 255, 25),
    accent = Color(28, 171, 98), pressed = Color(19, 143, 80), active = Color(78, 219, 144),
    warning = Color(255, 190, 136), tint = Color(81, 62, 87, 200), shade = Color(25, 18, 31, 160),
    icon = Color(233, 224, 234, 180),
    tag = Color(22, 18, 25, 204), shadow = Color(10, 6, 14, 11),
}
local blur = Material('pp/blurscreen')
local fade = Material('vgui/gradient-d')
local header = Material('vgui/gradient-r')
local logo = Material('octoteam/attachments/logo.png', 'smooth')

surface.CreateFont('dbgAttachments.title', {font = 'Segoe UI', size = 34, weight = 400, extended = true})
surface.CreateFont('dbgAttachments.label', {font = 'Roboto', size = 18, weight = 500, extended = true})
surface.CreateFont('dbgAttachments.small', {font = 'Roboto', size = 15, weight = 400, extended = true})
surface.CreateFont('dbgAttachments.button', {font = 'Roboto', size = 17, weight = 600, extended = true})

local function savePosition(frame)
    local x, y = frame:GetPos()
    cookie.Set(positionCookie, string.format('%d %d', x, y))
end

local function activeWeapon()
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:Alive() then return end
    local weapon = ply:GetActiveWeapon()
    if IsValid(weapon) and weapon.IsOctoWeapon and weapon.Spawnable then return weapon end
end

local function formatKey()
    return string.upper(input.GetKeyName(menuKey:GetInt()) or 'J')
end

local function openMenu()
    if IsValid(menu) then menu:Close() return end
    local weapon = activeWeapon()
    if not IsValid(weapon) then return end
    local slots = attachments.getSlots(weapon) or {}

    local frame = vgui.Create('DFrame')
    menu = frame
    frame.weapon = weapon
    frame:SetTitle('')
    frame:ShowCloseButton(false)
    frame:SetDraggable(true)
    frame:SetScreenLock(true)
    frame:SetSizable(false)
    frame:DockPadding(16, 77, 16, 12)
    frame:SetSize(math.min(910, ScrW() - 24), math.min(540, ScrH() - 24))
    local x, y = cookie.GetString(positionCookie, ''):match('^(%d+) (%d+)$')
    if x then
        frame:SetPos(math.Clamp(tonumber(x), 0, ScrW() - frame:GetWide()),
            math.Clamp(tonumber(y), 0, ScrH() - frame:GetTall()))
    else
        frame:Center()
    end
    frame:MakePopup()
    local frameThink, frameRelease, frameClose = frame.Think, frame.OnMouseReleased, frame.Close
    frame.OnMousePressed = function(self, key)
        if key ~= MOUSE_LEFT then return end
        local cursorX, cursorY = self:CursorPos()
        if cursorY < 0 or cursorY >= 65 then return end
        self.Dragging = {cursorX, cursorY}
        self:MouseCapture(true)
    end
    frame.OnMouseReleased = function(self, key)
        if key ~= MOUSE_LEFT then return end
        if self.Dragging then savePosition(self) end
        frameRelease(self, key)
    end
    frame.Close = function(self)
        if self.Dragging then savePosition(self) end
        frameClose(self)
    end
    frame.OnKeyCodePressed = function(self, key) if key == KEY_ESCAPE then self:Close() end end
    frame.Paint = function(_, w, h)
        -- Capture the game before drawing the frame so only the preview shows the blurred scene.
        render.UpdateScreenEffectTexture()
        local clipped = DisableClipping(true)
        for spread = 24, 2, -2 do
            draw.RoundedBox(10 + spread, -spread, 5 - spread, w + spread * 2, h + spread * 2, palette.shadow)
        end
        DisableClipping(clipped)
        draw.RoundedBox(10, 0, 0, w, h, palette.edge)
        draw.RoundedBox(10, 1, 1, w - 2, h - 2, palette.frame)
        draw.RoundedBoxEx(10, 1, 1, w - 2, 64, palette.panel, true, true, false, false)
        surface.SetMaterial(header)
        surface.SetDrawColor(158, 93, 122, 29)
        surface.DrawTexturedRect(3, 3, w - 6, 62)
        surface.SetDrawColor(palette.line)
        surface.DrawRect(1, 65, w - 2, 1)
        surface.DrawRect(1, h - 40, w - 2, 1)
        surface.SetMaterial(logo)
        surface.SetDrawColor(color_white)
        surface.DrawTexturedRect(17, 16, 34, 34)
        draw.SimpleText('Обвесы', 'dbgAttachments.small', 61, 8, palette.muted)
        draw.SimpleText(weapon:GetPrintName(), 'dbgAttachments.title', 60, 23, palette.text)
    end

    local close = vgui.Create('DButton', frame)
    close:SetSize(38, 34)
    close:SetPos(frame:GetWide() - 53, 17)
    close:SetText('')
    close:SetTooltip('Закрыть')
    close.DoClick = function() frame:Close() end
    close.Paint = function(self, w, h)
        if self:IsHovered() then draw.RoundedBox(5, 0, 0, w, h, palette.hover) end
        draw.SimpleText('×', 'dbgAttachments.title', w / 2, h / 2 - 2, palette.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    local footer = vgui.Create('DPanel', frame)
    footer:Dock(BOTTOM)
    footer:DockMargin(0, 9, 0, 0)
    footer:SetTall(26)
    footer.Paint = function(_, w, h)
        local pending = frame.pending
        if pending and RealTime() > pending.deadline then
            frame.pending = nil
            frame.message = 'Сервер не подтвердил изменение'
        end
        draw.SimpleText(frame.pending and 'Применяем…' or frame.message or '', 'dbgAttachments.small', 4, h / 2,
            frame.message and palette.warning or palette.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        local flashlight = attachments.get(weapon, 'flashlight') > 0 and 'F   Фонарь     ' or ''
        draw.SimpleText(flashlight .. formatKey() .. ' / Esc   Закрыть', 'dbgAttachments.small', w - 4, h / 2,
            palette.muted, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end

    local list = vgui.Create('DScrollPanel', frame)
    list:Dock(LEFT)
    list:DockMargin(0, 0, 12, 0)
    list:SetWide(math.min(248, math.floor(frame:GetWide() * .34)))
    local bar = list:GetVBar()
    bar:SetHideButtons(true)
    bar:SetWide(5)
    bar.Paint = function() end
    bar.btnGrip.Paint = function(_, w, h) draw.RoundedBox(2, 0, 0, w, h, palette.edge) end

    local body = vgui.Create('DPanel', frame)
    body.Paint = function(_, w, h) draw.RoundedBox(8, 0, 0, w, h, palette.panel) end
    body:Dock(FILL)
    body:DockPadding(10, 10, 10, 10)
    local options = vgui.Create('DPanel', body)
    options:Dock(BOTTOM)
    options:DockMargin(0, 8, 0, 0)
    options:SetTall(42)
    options.Paint = function() end

    local preview = vgui.Create('DPanel', body)
    preview:Dock(FILL)
    preview.Paint = function(self, w, h)
        local x, y = self:LocalToScreen(0, 0)
        blur:SetFloat('$blur', 1.65)
        blur:Recompute()
        surface.SetMaterial(blur)
        surface.SetDrawColor(color_white)
        surface.DrawTexturedRect(-x, -y, ScrW(), ScrH())
        surface.SetDrawColor(palette.tint)
        surface.DrawRect(0, 0, w, h)
        surface.SetMaterial(fade)
        surface.SetDrawColor(palette.shade)
        surface.DrawTexturedRect(0, 0, w, h)
        surface.SetDrawColor(palette.line)
        surface.DrawOutlinedRect(0, 0, w, h)
    end

    local model = vgui.Create('DModelPanel', preview)
    model:Dock(FILL)
    model:SetFOV(34)
    model.PreDrawModel = function() render.SetColorModulation(2, 2, 2) end
    model.PostDrawModel = function() render.SetColorModulation(1, 1, 1) end
    model:SetAmbientLight(Color(135, 131, 149))
    model:SetDirectionalLight(BOX_TOP, Color(255, 241, 225))
    model:SetDirectionalLight(BOX_FRONT, Color(226, 222, 240))
    model:SetDirectionalLight(BOX_LEFT, Color(207, 210, 239))
    model:SetDirectionalLight(BOX_RIGHT, Color(235, 220, 222))
    model:SetModel(weapon.WorldModel or '')
    model.LayoutEntity = function(self, entity)
        if self:IsHovered() and input.IsMouseDown(MOUSE_LEFT) then
            local mouse = gui.MouseX()
            self.dragX = self.dragX or mouse
            self.yaw = (self.yaw or 0) + (mouse - self.dragX) * .5
            self.dragX = mouse
        else
            self.dragX = nil
        end
        entity:SetAngles(Angle(0, self.yaw or 0, 0))
        local pending = frame.pending
        attachments.applyAppearance(weapon, entity, pending and pending.slot, pending and pending.value, 0)
    end
    local entity = model:GetEntity()
    if IsValid(entity) then
        local mins, maxs = entity:GetRenderBounds()
        local center = (mins + maxs) * .5
        local size = math.max((maxs - mins):Length(), 12)
        model:SetLookAt(center)
        model:SetCamPos(center + Vector(.22, -1, .22):GetNormalized() * size * 1.48)
    end

    local details = vgui.Create('DPanel', preview)
    details:SetMouseInputEnabled(false)
    details:Dock(BOTTOM)
    details:SetTall(32)
    details.Paint = function(_, w, h)
        local primary = weapon.Primary
        if not primary then return end
        local stats = {
            string.format('Магазин  %d', primary.ClipSize),
            string.format('Темп  %d/мин', primary.RPM),
            string.format('Урон  %d', primary.Damage),
        }
        surface.SetFont('dbgAttachments.small')
        local width = 0
        for _, stat in ipairs(stats) do width = width + surface.GetTextSize(stat) + 26 end
        local x = math.floor((w - width + 6) / 2)
        for _, stat in ipairs(stats) do
            local size = surface.GetTextSize(stat) + 20
            draw.RoundedBox(12, x, 0, size, 24, palette.tag)
            draw.SimpleText(stat, 'dbgAttachments.small', x + size / 2, 12, palette.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            x = x + size + 6
        end
    end

    local function selectSlot(slot)
        frame.slot = slot
        options:Clear()
        if not slot then return end
        for i, caption in ipairs(slot.options) do
            local value = i - 1
            local button = vgui.Create('DButton', options)
            button:Dock(LEFT)
            button:DockMargin(0, 0, i == #slot.options and 0 or 6, 0)
            button:SetText('')
            button:SetTooltip(caption)
            button.Paint = function(self, w, h)
                local current = attachments.get(weapon, slot.key) == value
                local pending = frame.pending and frame.pending.slot == slot.id and frame.pending.value == value
                local color = self:IsHovered() and palette.hover or palette.row
                if current and not (frame.pending and frame.pending.slot == slot.id) then color = palette.accent end
                if pending or self:IsDown() then color = palette.pressed end
                draw.RoundedBox(5, 0, 0, w, h, color)
                draw.SimpleText(caption, 'dbgAttachments.button', w / 2, h / 2, palette.text,
                    TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
            button.DoClick = function()
                if frame.pending or attachments.get(weapon, slot.key) == value then return end
                frame.message = nil
                frame.pending = {slot = slot.id, value = value, deadline = RealTime() + 1.5}
                net.Start(attachments.request)
                    net.WriteEntity(weapon)
                    net.WriteUInt(slot.id, 4)
                    net.WriteUInt(value, 2)
                net.SendToServer()
            end
        end
        options.PerformLayout = function(self, w)
            local count = #slot.options
            local width = math.floor((w + 6) / count) - 6
            for i, button in ipairs(self:GetChildren()) do
                button:SetWide(i == count and w - (width + 6) * (count - 1) or width)
            end
        end
        options:InvalidateLayout(true)
    end

    for _, slot in ipairs(slots) do
        local option = Material(slot.icon, 'smooth')
        local button = list:Add('DButton')
        button:Dock(TOP)
        button:DockMargin(0, 0, 4, 6)
        button:SetTall(54)
        button:SetText('')
        button.DoClick = function() selectSlot(slot) end
        button.Paint = function(self, w, h)
            local selected = frame.slot == slot
            draw.RoundedBox(6, 0, 0, w, h, selected and palette.selected or self:IsHovered() and palette.hover or palette.row)
            if selected then draw.RoundedBox(1, 12, h - 2, w - 24, 2, palette.text) end
            draw.RoundedBox(5, 10, 11, 32, 32, palette.icon)
            surface.SetDrawColor(color_white)
            surface.SetMaterial(option)
            surface.DrawTexturedRect(13, 14, 26, 26)
            draw.SimpleText(slot.title, 'dbgAttachments.label', 51, 6, palette.text)
            local value = attachments.get(weapon, slot.key)
            draw.SimpleText(slot.options[value + 1] or slot.options[1], 'dbgAttachments.small', 51, 28, palette.muted)
            if value > 0 then draw.RoundedBox(4, w - 19, h / 2 - 4, 8, 8, palette.active) end
        end
    end
    selectSlot(slots[1])
    if #slots == 0 then
        frame.message = 'Для этого оружия нет доступных обвесов'
        options:SetVisible(false)
    end

    frame.Think = function(self)
        if activeWeapon() ~= self.weapon then self:Close() return end
        frameThink(self)
    end
end

net.Receive(attachments.result, function()
    local weapon = net.ReadEntity()
    local slotID, status = net.ReadUInt(4), net.ReadUInt(2)
    if not IsValid(menu) or menu.weapon ~= weapon or not menu.pending or menu.pending.slot ~= slotID then return end
    menu.pending = nil
    menu.message = ({[1] = 'Дождись завершения перезарядки', [2] = 'В запасе нет места для лишних патронов'})[status]
end)

local wasDown = false
hook.Add('Think', 'octoweapons.attachments.key', function()
    local down = input.IsKeyDown(menuKey:GetInt())
    local pressed = down and not wasDown
    wasDown = down
    if not pressed or gui.IsGameUIVisible() or gui.IsConsoleVisible() then return end
    if IsValid(menu) or (not vgui.CursorVisible() and not IsValid(vgui.GetKeyboardFocus())) then openMenu() end
end)

concommand.Add('dbg_weapons_attachments', openMenu)

hook.Add('CreateMove', 'octoweapons.attachments.menu', function(cmd)
    if not IsValid(menu) then return end
    cmd:RemoveKey(IN_ATTACK)
    cmd:RemoveKey(IN_ATTACK2)
    cmd:RemoveKey(IN_RELOAD)
end)
