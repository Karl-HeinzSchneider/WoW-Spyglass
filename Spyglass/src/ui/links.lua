---@type string, Spyglass
local _, app = ...

app.ui = app.ui or {}

---@param link string
---@return boolean handled
function app.ui.HandleModifiedLinkClick(link)
    if HandleModifiedItemClick(link) then
        return true
    end
    if not IsModifiedClick("CHATLINK") then
        return false
    end

    if ChatFrameUtil.InsertLink(link) then
        return true
    end

    local editBox = ChatFrameUtil.GetActiveWindow()
    if not editBox or not editBox:IsVisible() then
        return false
    end

    editBox:Insert(link)
    return true
end
