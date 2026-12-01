--!nonstrict

--[=[
	@class MenuPromptService
]=]

local require = require(script.Parent.loader).load(script)

local Blend = require("Blend")
local GameScalingUtils = require("GameScalingUtils")
local Maid = require("Maid")
local MenuPrompt = require("MenuPrompt")
local MenuPromptScreenGuiProvider = require("MenuPromptScreenGuiProvider")
local Observable = require("Observable")
local Promise = require("Promise")
local PromptQueue = require("PromptQueue")
local Rx = require("Rx")
local RxBrioUtils = require("RxBrioUtils")
local RxCollectionServiceUtils = require("RxCollectionServiceUtils")
local ServiceBag = require("ServiceBag")
local ValueObject = require("ValueObject")

local MenuPromptService = {}
MenuPromptService.ServiceName = "MenuPromptService"

export type MenuPromptService = typeof(setmetatable(
	{} :: {
		_maid: Maid.Maid,
		_queue: PromptQueue.PromptQueue,
		_screenGui: ScreenGui,
		_hideTag: ValueObject.ValueObject<string>,
		_serviceBag: ServiceBag.ServiceBag
	},
	{} :: typeof({__index = MenuPromptService})
))

function MenuPromptService.Init(self: MenuPromptService, serviceBag: ServiceBag.ServiceBag)
	self._maid = Maid.new()
	self._queue = self._maid:Add(PromptQueue.new())
	self._screenGui = self._maid:Add(serviceBag:GetService(MenuPromptScreenGuiProvider):Get("MENU_PROMPT"))
	self._hideTag = self._maid:Add(ValueObject.new("HideWhenPromptShowing", "string"))
	self._serviceBag = serviceBag
end

function MenuPromptService.Start(self: MenuPromptService)
	self._maid:GiveTask(self._hideTag:Observe():Pipe({
		Rx.switchMap(function(tag)
			return RxCollectionServiceUtils.observeTaggedBrio(tag)
		end),
		RxBrioUtils.where(function(obj)
			return obj:IsA("GuiObject")
		end)
	}):Subscribe(function(brio)
		local maid, guiObject = brio:ToMaidAndValue()

		maid:GiveTask(self._queue:ObserveIsShowing():Subscribe(function(showing)
			guiObject.Visible = not showing
		end))
	end))
end

function MenuPromptService._renderUICorner(self: MenuPromptService, object: GuiObject): Observable.Observable<UICorner>
	return Blend.New "UICorner" {
		CornerRadius = GameScalingUtils.observeDialogPadding(self._screenGui),
		Parent = object
	}
end

function MenuPromptService.SetScreenGui(self: MenuPromptService, screenGui: ScreenGui): MenuPromptService
	self._screenGui = screenGui or error("No ScreenGui")

	return self
end

function MenuPromptService.PushPrompt(self: MenuPromptService, promptBodyBuilder: MenuPrompt.PromptBodyBuilder): MenuPrompt.MenuPrompt
	local maid = Maid.new()

	local prompt = maid:Add(MenuPrompt.new(promptBodyBuilder, self._serviceBag))
	prompt.Gui.Parent = self._screenGui

	maid:GiveTask(GameScalingUtils.renderDialogPadding({
		Parent = prompt.Gui,
		ScreenGui = self._screenGui
	}):Subscribe())
	maid:GiveTask(self:_renderUICorner(prompt.Gui):Subscribe())

	self._maid:GivePromise(self._queue:Queue(prompt)):Finally(function()
		maid:DoCleaning()
	end)

	return prompt
end

function MenuPromptService.HideCurrent(self: MenuPromptService, doNotAnimate: boolean?): Promise.Promise<()>
	return self._queue:HideCurrent(doNotAnimate)
end

function MenuPromptService.ClearQueue(self: MenuPromptService, doNotAnimate: boolean?): ()
	self._queue:Clear(doNotAnimate)
end

function MenuPromptService.ObserveIsShowing(self: MenuPromptService): Observable.Observable<boolean>
	return self._queue:ObserveIsShowing()
end

function MenuPromptService.SetHideTag(self: MenuPromptService, tag: string): ()
	self._hideTag.Value = tag
end

function MenuPromptService.GetHideTag(self: MenuPromptService): string
	return self._hideTag.Value
end

function MenuPromptService.Destroy(self: MenuPromptService): ()
	self._maid:DoCleaning()
end

return MenuPromptService
