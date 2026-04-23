//+------------------------------------------------------------------+
//|                                              ICT_5Min_Strategy.mq5 |
//|                                    ICT 5-Minute Candle Pattern EA |
//|                                   Based on 8AM High/Low Breakout  |
//+------------------------------------------------------------------+
#property copyright "ICT Strategy"
#property link      ""
#property version   "1.00"
#property strict

#include <Trade\Trade.mqh>

//--- Input Parameters
input group "=== Time Settings ==="
input int     StartHour = 8;                    // Start Hour (8 AM)
input int     StartMinute = 0;                  // Start Minute
input int     TradeDurationHours = 2;           // Trade Duration (2 hours)
input ENUM_DAY_OF_WEEK TradingDays[] = {DAILY_MONDAY, DAILY_TUESDAY, DAILY_WEDNESDAY, DAILY_THURSDAY, DAILY_FRIDAY}; // Trading Days

input group "=== Candle Pattern Settings ==="
input bool    AllowDoji = true;                 // Allow Doji Candles
input double  DojiThreshold = 0.3;              // Doji Body Threshold (% of total range)

input group "=== Risk Management ==="
input double  StopLossPoints = 50;              // Stop Loss in Points
input double  StopLossPercent = 1.0;            // Stop Loss in Percent
input double  TakeProfitPoints = 100;           // Take Profit in Points
input double  TakeProfitPercent = 2.0;          // Take Profit in Percent
input double  LotSize = 0.01;                   // Lot Size
input bool    UseMoneyManagement = false;       // Use Money Management
input double  RiskPercent = 1.0;                // Risk Percent per Trade

input group "=== Compounding ==="
input bool    EnableCompounding = true;         // Enable Compounding
input double  CompoundingStep = 100.0;          // Balance Step for Lot Increase
input double  LotIncrement = 0.01;              // Lot Increment per Step

input group "=== Carryover Settings ==="
input bool    EnableCarryover = true;           // Enable Carryover Filter
input int     CarryoverStartHour = 10;          // Carryover Start Hour (2 hours after 8 AM)
input int     CarryoverEndHour = 18;            // Carryover End Hour

input group "=== Advanced Settings ==="
input int     MagicNumber = 88888;              // Magic Number
input string  CommentText = "ICT_5Min";         // Trade Comment
input bool    ShowInfo = true;                  // Show Info Panel

//--- Global Variables
CTrade trade;
datetime lastSignalTime = 0;
bool signalGenerated = false;
double signalHigh = 0;
double signalLow = 0;
int signalDirection = 0; // 1 = Buy, -1 = Sell

//+------------------------------------------------------------------+
//| Expert initialization function                                     |
//+------------------------------------------------------------------+
int OnInit()
{
   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints(10);
   trade.SetTypeFilling(ORDER_FILLING_IOC);
   trade.SetAsyncMode(false);
   
   // Initialize arrays
   ArrayResize(TradingDays, 5);
   TradingDays[0] = DAILY_MONDAY;
   TradingDays[1] = DAILY_TUESDAY;
   TradingDays[2] = DAILY_WEDNESDAY;
   TradingDays[3] = DAILY_THURSDAY;
   TradingDays[4] = DAILY_FRIDAY;
   
   Print("ICT 5-Min Strategy Initialized Successfully");
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                   |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   Comment("");
}

//+------------------------------------------------------------------+
//| Expert tick function                                               |
//+------------------------------------------------------------------+
void OnTick()
{
   // Check if current day is a trading day
   if(!IsTradingDay())
      return;
   
   // Get current time
   MqlDateTime currentTime;
   TimeToStruct(TimeCurrent(), currentTime);
   
   // Check if within trading hours
   if(!IsWithinTradingHours(currentTime))
   {
      // Reset signal if outside trading window
      if(signalGenerated && !IsWithinCarryoverHours(currentTime))
      {
         signalGenerated = false;
         signalDirection = 0;
      }
      return;
   }
   
   // Check for new signal at 8:05 AM (after first 5-min candle completes)
   if(!signalGenerated && IsSignalTime(currentTime))
   {
      DetectCandlePattern();
   }
   
   // Execute trade if signal exists
   if(signalGenerated)
   {
      ExecuteTrade();
   }
   
   // Manage existing positions
      ManagePositions();
   
   // Show info panel
   if(ShowInfo)
      ShowInfoPanel();
}

//+------------------------------------------------------------------+
//| Check if current day is a trading day                              |
//+------------------------------------------------------------------+
bool IsTradingDay()
{
   MqlDateTime currentTime;
   TimeToStruct(TimeCurrent(), currentTime);
   
   for(int i = 0; i < ArraySize(TradingDays); i++)
   {
      if(currentTime.day_of_week == TradingDays[i])
         return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Check if within trading hours                                      |
//+------------------------------------------------------------------+
bool IsWithinTradingHours(const MqlDateTime &time)
{
   int currentMinutes = time.hour * 60 + time.min;
   int startMinutes = StartHour * 60 + StartMinute;
   int endMinutes = (StartHour + TradeDurationHours) * 60 + StartMinute;
   
   return (currentMinutes >= startMinutes && currentMinutes <= endMinutes);
}

//+------------------------------------------------------------------+
//| Check if within carryover hours                                    |
//+------------------------------------------------------------------+
bool IsWithinCarryoverHours(const MqlDateTime &time)
{
   if(!EnableCarryover)
      return true;
   
   return (time.hour >= CarryoverStartHour && time.hour <= CarryoverEndHour);
}

//+------------------------------------------------------------------+
//| Check if it's signal generation time (8:05 AM)                     |
//+------------------------------------------------------------------+
bool IsSignalTime(const MqlDateTime &time)
{
   // Signal generated at 8:05 AM (after first 5-min candle closes)
   return (time.hour == StartHour && time.min == 5);
}

//+------------------------------------------------------------------+
//| Detect candle pattern (Red-Green or Green-Red)                     |
//+------------------------------------------------------------------+
void DetectCandlePattern()
{
   // Get last two completed candles
   double open1 = iOpen(_Symbol, PERIOD_M5, 2);
   double close1 = iClose(_Symbol, PERIOD_M5, 2);
   double high1 = iHigh(_Symbol, PERIOD_M5, 2);
   double low1 = iLow(_Symbol, PERIOD_M5, 2);
   
   double open2 = iOpen(_Symbol, PERIOD_M5, 1);
   double close2 = iClose(_Symbol, PERIOD_M5, 1);
   double high2 = iHigh(_Symbol, PERIOD_M5, 1);
   double low2 = iLow(_Symbol, PERIOD_M5, 1);
   
   // Determine candle colors
   bool candle1Green = close1 > open1;
   bool candle1Red = close1 < open1;
   bool candle2Green = close2 > open2;
   bool candle2Red = close2 < open2;
   
   // Check for Doji
   bool candle1Doji = IsDoji(open1, close1, high1, low1);
   bool candle2Doji = IsDoji(open2, close2, high2, low2);
   
   // Pattern detection: Red-Green or Green-Red
   bool redGreen = (candle1Red || candle1Doji) && (candle2Green || candle2Doji) && candle1Red && candle2Green;
   bool greenRed = (candle1Green || candle1Doji) && (candle2Red || candle2Doji) && candle1Green && candle2Red;
   
   // Allow Doji variation
   if(AllowDoji)
   {
      redGreen = redGreen || ((candle1Red || candle1Doji) && candle2Green && (close2 > open2));
      greenRed = greenRed || ((candle1Green || candle1Doji) && candle2Red && (close2 < open2));
   }
   
   if(redGreen)
   {
      // Bullish pattern: Red then Green
      signalHigh = MathMax(high1, high2);
      signalLow = MathMin(low1, low2);
      signalDirection = 1; // Buy
      signalGenerated = true;
      lastSignalTime = TimeCurrent();
      
      Print("Bullish Pattern Detected (Red-Green) - High: ", signalHigh, " Low: ", signalLow);
   }
   else if(greenRed)
   {
      // Bearish pattern: Green then Red
      signalHigh = MathMax(high1, high2);
      signalLow = MathMin(low1, low2);
      signalDirection = -1; // Sell
      signalGenerated = true;
      lastSignalTime = TimeCurrent();
      
      Print("Bearish Pattern Detected (Green-Red) - High: ", signalHigh, " Low: ", signalLow);
   }
}

//+------------------------------------------------------------------+
//| Check if candle is a Doji                                          |
//+------------------------------------------------------------------+
bool IsDoji(double open, double close, double high, double low)
{
   double totalRange = high - low;
   if(totalRange == 0) return true;
   
   double bodySize = MathAbs(close - open);
   double threshold = totalRange * DojiThreshold;
   
   return (bodySize <= threshold);
}

//+------------------------------------------------------------------+
//| Execute trade based on signal                                      |
//+------------------------------------------------------------------+
void ExecuteTrade()
{
   // Check if position already exists
   if(PositionSelect(_Symbol))
   {
      ulong magic = PositionGetInteger(POSITION_MAGIC);
      if(magic == MagicNumber)
         return; // Position already exists
   }
   
   double currentPrice = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double askPrice = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   
   // Calculate lot size
   double lotSize = CalculateLotSize();
   
   // Calculate SL and TP
   double sl = 0, tp = 0;
   
   if(signalDirection == 1) // Buy
   {
      // Buy stop above combined high
      double entryPrice = signalHigh + Point();
      
      // Calculate SL (points and percent)
      double slPoints = entryPrice - StopLossPoints * Point();
      double slPercent = entryPrice * (1 - StopLossPercent / 100.0);
      sl = MathMax(slPoints, slPercent);
      
      // Calculate TP (points and percent)
      double tpPoints = entryPrice + TakeProfitPoints * Point();
      double tpPercent = entryPrice * (1 + TakeProfitPercent / 100.0);
      tp = MathMin(tpPoints, tpPercent);
      
      // Place Buy Stop order
      if(trade.BuyStop(lotSize, entryPrice, _Symbol, sl, tp, CommentText, MagicNumber))
      {
         Print("Buy Stop Order Placed at: ", entryPrice, " SL: ", sl, " TP: ", tp);
      }
   }
   else if(signalDirection == -1) // Sell
   {
      // Sell stop below combined low
      double entryPrice = signalLow - Point();
      
      // Calculate SL (points and percent)
      double slPoints = entryPrice + StopLossPoints * Point();
      double slPercent = entryPrice * (1 + StopLossPercent / 100.0);
      sl = MathMin(slPoints, slPercent);
      
      // Calculate TP (points and percent)
      double tpPoints = entryPrice - TakeProfitPoints * Point();
      double tpPercent = entryPrice * (1 - TakeProfitPercent / 100.0);
      tp = MathMax(tpPoints, tpPercent);
      
      // Place Sell Stop order
      if(trade.SellStop(lotSize, entryPrice, _Symbol, sl, tp, CommentText, MagicNumber))
      {
         Print("Sell Stop Order Placed at: ", entryPrice, " SL: ", sl, " TP: ", tp);
      }
   }
}

//+------------------------------------------------------------------+
//| Calculate lot size with compounding                                |
//+------------------------------------------------------------------+
double CalculateLotSize()
{
   double baseLot = LotSize;
   
   if(EnableCompounding)
   {
      double balance = AccountInfoDouble(ACCOUNT_BALANCE);
      double steps = MathFloor(balance / CompoundingStep);
      baseLot = LotSize + (steps * LotIncrement);
   }
   
   if(UseMoneyManagement)
   {
      double balance = AccountInfoDouble(ACCOUNT_BALANCE);
      double riskAmount = balance * (RiskPercent / 100.0);
      double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
      double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
      
      if(tickValue > 0 && tickSize > 0)
      {
         double slDistance = StopLossPoints;
         if(StopLossPercent > 0)
         {
            double price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
            slDistance = MathMax(slDistance, price * (StopLossPercent / 100.0) / tickSize);
         }
         
         double calculatedLot = riskAmount / (slDistance * tickValue / tickSize);
         baseLot = MathMin(baseLot, calculatedLot);
      }
   }
   
   // Normalize lot size
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   
   baseLot = MathMax(minLot, MathMin(maxLot, baseLot));
   baseLot = MathRound(baseLot / lotStep) * lotStep;
   
   return baseLot;
}

//+------------------------------------------------------------------+
//| Manage existing positions                                          |
//+------------------------------------------------------------------+
void ManagePositions()
{
   if(!PositionSelect(_Symbol))
      return;
   
   ulong magic = PositionGetInteger(POSITION_MAGIC);
   if(magic != MagicNumber)
      return;
   
   // Check if outside carryover hours and no profit
   MqlDateTime currentTime;
   TimeToStruct(TimeCurrent(), currentTime);
   
   if(EnableCarryover && !IsWithinCarryoverHours(currentTime))
   {
      double profit = PositionGetDouble(POSITION_PROFIT);
      if(profit <= 0)
      {
         trade.PositionClose(_Symbol);
         Print("Position closed - Outside carryover hours");
         signalGenerated = false;
      }
   }
   
   // Check if trading duration expired
   if(!IsWithinTradingHours(currentTime))
   {
      double profit = PositionGetDouble(POSITION_PROFIT);
      if(profit <= 0 && !IsWithinCarryoverHours(currentTime))
      {
         trade.PositionClose(_Symbol);
         Print("Position closed - Trading duration expired");
         signalGenerated = false;
      }
   }
}

//+------------------------------------------------------------------+
//| Show info panel                                                    |
//+------------------------------------------------------------------+
void ShowInfoPanel()
{
   string info = "\n========== ICT 5-Min Strategy ==========\n";
   info += "Symbol: " + _Symbol + "\n";
   info += "Timeframe: M5\n";
   info += "Trading Days: " + GetTradingDaysString() + "\n";
   info += "Trading Hours: " + IntegerToString(StartHour) + ":00 - " + IntegerToString(StartHour + TradeDurationHours) + ":00\n";
   info += "Signal Generated: " + (signalGenerated ? "YES" : "NO") + "\n";
   
   if(signalGenerated)
   {
      info += "Pattern Direction: " + (signalDirection == 1 ? "BULLISH (Red-Green)" : "BEARISH (Green-Red)") + "\n";
      info += "Signal High: " + DoubleToString(signalHigh, _Digits) + "\n";
      info += "Signal Low: " + DoubleToString(signalLow, _Digits) + "\n";
   }
   
   info += "Compounding: " + (EnableCompounding ? "ON" : "OFF") + "\n";
   info += "Current Lot: " + DoubleToString(CalculateLotSize(), 2) + "\n";
   info += "Balance: " + DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE), 2) + "\n";
   info += "Equity: " + DoubleToString(AccountInfoDouble(ACCOUNT_EQUITY), 2) + "\n";
   
   if(PositionSelect(_Symbol))
   {
      ulong magic = PositionGetInteger(POSITION_MAGIC);
      if(magic == MagicNumber)
      {
         double profit = PositionGetDouble(POSITION_PROFIT);
         info += "Active Position Profit: " + DoubleToString(profit, 2) + "\n";
      }
   }
   
   info += "==========================================\n";
   
   Comment(info);
}

//+------------------------------------------------------------------+
//| Get trading days as string                                         |
//+------------------------------------------------------------------+
string GetTradingDaysString()
{
   string days = "";
   for(int i = 0; i < ArraySize(TradingDays); i++)
   {
      switch(TradingDays[i])
      {
         case DAILY_MONDAY: days += "Mon "; break;
         case DAILY_TUESDAY: days += "Tue "; break;
         case DAILY_WEDNESDAY: days += "Wed "; break;
         case DAILY_THURSDAY: days += "Thu "; break;
         case DAILY_FRIDAY: days += "Fri "; break;
         case DAILY_SATURDAY: days += "Sat "; break;
         case DAILY_SUNDAY: days += "Sun "; break;
      }
   }
   return days;
}
//+------------------------------------------------------------------+
