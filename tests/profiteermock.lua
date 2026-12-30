-- A stand-in for the Forever Profiteer addon: only the functions Forvender calls, written for the tests.
return function(M)
	local listeners, FP = {}, { db = {}, Analyzer = {}, Selling = { vbSkip = {} }, Merchant = {}, Widgets = {} }
	ForeverProfiteer = FP
	M.loaded = M.loaded or {}; M.loaded.ForeverProfiteer = true
	function FP:On(e, fn) listeners[e] = listeners[e] or {}; table.insert(listeners[e], fn) end
	function M.FP(e, ...) for _, fn in ipairs(listeners[e] or {}) do fn(...) end end
	FP.rows = { 13, 4, 24 } -- item ids whose best use is the vendor
	function FP.Analyzer:Rows() return FP.rows end
	function FP.Selling.SetItems() return {} end
	function FP.Selling:Stacks(id, _, locked)
		local list = {}
		for b = 0, 5 do for s = 1, C_Container.GetContainerNumSlots(b) or 0 do local i = C_Container.GetContainerItemInfo(b, s)
			if i and i.itemID == id and (locked or not i.isLocked) then list[#list + 1] = { bag = b, slot = s, count = i.stackCount } end end end
		return list
	end
	function FP.Selling:VendorBestList(rows)
		local list, total, names, kinds = {}, 0, 0, {}
		for _, id in ipairs(rows) do local stacks = self:Stacks(id, "", true)
			if stacks[1] then
				local skip = self.vbSkip[id]; kinds[#kinds + 1] = { id = id, skip = skip }; names = names + (skip and 0 or 1)
				for _, s in ipairs(skip and {} or stacks) do if #list < 12 then list[#list + 1] = { bag = s.bag, slot = s.slot }; total = total + M.items[id].sell * s.count end end
			end end
		return list, total, names, kinds
	end
	function FP.Selling:SellAllVendorBest(rows, noAsk) M.calls[#M.calls + 1] = "best:" .. tostring(noAsk); for _, s in ipairs((self:VendorBestList(rows))) do C_Container.UseContainerItem(s.bag, s.slot) end end
	function FP.Merchant:BuyListSupplies() M.calls[#M.calls + 1] = "supplies" end
	function FP.Merchant:SellList(auto) M.calls[#M.calls + 1] = "selllist:" .. tostring(auto); local sets = FP.Selling.SetItems()
		for _, id in ipairs(FP.marks or {}) do for _, s in ipairs(sets[id] and {} or FP.Selling:Stacks(id)) do C_Container.UseContainerItem(s.bag, s.slot) end end end
	function FP.Widgets.PlaceBeside() end
	-- Its buttons, made when the first vendor opens
	local ev = CreateFrame("Frame"); ev:RegisterEvent("MERCHANT_SHOW"); ev:RegisterEvent("MERCHANT_CLOSED")
	ev:SetScript("OnEvent", function(_, e)
		if e == "MERCHANT_SHOW" then
			if not M.fp then
				M.fp = CreateFrame("Frame", nil, UIParent); M.fp:SetSize(190, 24)
				local function button(label, shown) local b = CreateFrame("Button", nil, M.fp); b.text = b:CreateFontString(); b.text:SetText(label); b:SetShown(shown); rawset(b, "IsEnabled", function() return true end); return b end
				M.fpBest, M.fpSupplies, M.fpList = button("Sell vendor-best (3) · 48s", true), button("Buy list supplies (2) · 5s", false), button("Sell list (1) · 7s", false)
				rawset(M.fp, "GetChildren", function() return M.fpBest, M.fpSupplies, M.fpList end)
			end
			FP.Widgets.PlaceBeside(M.fp, MerchantFrame, "merchantButtonsOff", 4, -30, "merchantButtonsAt")
			M.fp:SetFrameStrata("HIGH"); M.fp:Show()
		elseif M.fp then M.fp:Hide() end
		M.FP("MERCHANT_STATE", e == "MERCHANT_SHOW")
	end)
end
