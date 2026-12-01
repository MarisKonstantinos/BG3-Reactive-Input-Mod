local function PrintMyTable(table)
    for x,y in pairs(table) do
        print(x," ",y)
    end
end

print("This is my second SE script talking.")

-- This is how you declare a var. Oh and this is a comment
local myVar = 5
print("My var: ", myVar)
if(myVar ~= 4) then
    print("myVar is not 4")
end

local myTable = {"Bread","Cheese","Wine","Grapes"}
PrintMyTable(myTable)
