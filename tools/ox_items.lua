return {
    ['testburger'] = {
        label = 'Test Burger',
        weight = 220,
        degrade = 60,
        client = {
            image = 'burger_chicken.png',
            status = { hunger = 200000 },
            anim = 'eating',
            prop = 'burger',
            usetime = 2500,
            export = 'ox_inventory_examples.testburger'
        },
        server = {
            export = 'ox_inventory_examples.testburger',
            test = 'what an amazingly delicious burger, amirite?'
        },
        buttons = {
            {
                label = 'Lick it',
                action = function(slot)
                    print('You licked the burger')
                end
            },
            {
                label = 'Squeeze it',
                action = function(slot)
                    print('You squeezed the burger :(')
                end
            },
            {
                label = 'What do you call a vegan burger?',
                group = 'Hamburger Puns',
                action = function(slot)
                    print('A misteak.')
                end
            },
            {
                label = 'What do frogs like to eat with their hamburgers?',
                group = 'Hamburger Puns',
                action = function(slot)
                    print('French flies.')
                end
            },
            {
                label = 'Why were the burger and fries running?',
                group = 'Hamburger Puns',
                action = function(slot)
                    print('Because they\'re fast food.')
                end
            }
        },
        consume = 0.3
    },

    ['bandage'] = {
        label = 'Bandage',
        weight = 115,
    },

    ['burger'] = {
        label = 'Burger',
        weight = 220,
        client = {
            status = { hunger = 200000 },
            anim = 'eating',
            prop = 'burger',
            usetime = 2500,
            notification = 'You ate a delicious burger'
        },
    },

    ['sprunk'] = {
        label = 'Sprunk',
        weight = 350,
        client = {
            status = { thirst = 200000 },
            anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
            prop = { model = `prop_ld_can_01`, pos = vec3(0.01, 0.01, 0.06), rot = vec3(5.0, 5.0, -180.5) },
            usetime = 2500,
            notification = 'You quenched your thirst with a sprunk'
        }
    },

    ['parachute'] = {
        label = 'Parachute',
        weight = 8000,
        stack = false,
        client = {
            anim = { dict = 'clothingshirt', clip = 'try_shirt_positive_d' },
            usetime = 1500
        }
    },

    ['garbage'] = {
        label = 'Garbage',
    },

    ['paperbag'] = {
        label = 'Paper Bag',
        weight = 1,
        stack = false,
        close = false,
        consume = 0
    },

    ['panties'] = {
        label = 'Knickers',
        weight = 10,
        consume = 0,
        client = {
            status = { thirst = -100000, stress = -25000 },
            anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
            prop = { model = `prop_cs_panties_02`, pos = vec3(0.03, 0.0, 0.02), rot = vec3(0.0, -13.5, -1.5) },
            usetime = 2500,
        }
    },

    ['lockpick'] = {
        label = 'Lockpick',
        weight = 160,
    },

    ['phone'] = {
        label = 'Phone',
        weight = 190,
        stack = false,
        consume = 0,
        client = {
            add = function(total)
                if total > 0 then
                    pcall(function() return exports.npwd:setPhoneDisabled(false) end)
                end
            end,

            remove = function(total)
                if total < 1 then
                    pcall(function() return exports.npwd:setPhoneDisabled(true) end)
                end
            end
        }
    },

    ['mustard'] = {
        label = 'Mustard',
        weight = 500,
        client = {
            status = { hunger = 25000, thirst = 25000 },
            anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
            prop = { model = `prop_food_mustard`, pos = vec3(0.01, 0.0, -0.07), rot = vec3(1.0, 1.0, -1.5) },
            usetime = 2500,
            notification = 'You... drank mustard'
        }
    },

    ['water'] = {
        label = 'Water',
        weight = 500,
        client = {
            status = { thirst = 200000 },
            anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
            prop = { model = `prop_ld_flow_bottle`, pos = vec3(0.03, 0.03, 0.02), rot = vec3(0.0, 0.0, -1.5) },
            usetime = 2500,
            cancel = true,
            notification = 'You drank some refreshing water'
        }
    },

    ['armour'] = {
        label = 'Bulletproof Vest',
        weight = 3000,
        stack = false,
        client = {
            anim = { dict = 'clothingshirt', clip = 'try_shirt_positive_d' },
            usetime = 3500
        }
    },

    ['clothing'] = {
        label = 'Clothing',
        consume = 0,
    },

    ['money'] = {
        label = 'Money',
    },

    ['black_money'] = {
        label = 'Dirty Money',
    },

    ['id_card'] = {
        label = 'Identification Card',
    },

    ['driver_license'] = {
        label = 'Drivers License',
    },

    ['weaponlicense'] = {
        label = 'Weapon License',
    },

    ['lawyerpass'] = {
        label = 'Lawyer Pass',
    },

    ['radio'] = {
        label = 'Radio',
        weight = 1000,
        allowArmed = true,
        consume = 0,
        client = {
            event = 'qbx_radio:client:use' -- mars: opens qbx_radio
        }
    },



    ['advancedlockpick'] = {
        label = 'Advanced Lockpick',
        weight = 500,
    },

    ['screwdriverset'] = {
        label = 'Screwdriver Set',
        weight = 500,
    },

    ['electronickit'] = {
        label = 'Electronic Kit',
        weight = 500,
    },

    ['cleaningkit'] = {
        label = 'Cleaning Kit',
        weight = 500,
    },

    ['repairkit'] = {
        label = 'Repair Kit',
        weight = 2500,
    },

    ['advancedrepairkit'] = {
        label = 'Advanced Repair Kit',
        weight = 4000,
    },

    ['diamond'] = {
        label = 'Diamond',
        weight = 1500,
    },

    ['diamond_ring'] = {
        label = 'Diamond Ring',
        weight = 1500,
    },

    ['rolex'] = {
        label = 'Golden Watch',
        weight = 1500,
    },

    ['goldbar'] = {
        label = 'Gold Bar',
        weight = 1500,
    },

    ['goldchain'] = {
        label = 'Golden Chain',
        weight = 1500,
    },

    ['10kgoldchain'] = {
        label = '10k Gold Chain',
        weight = 1500,
    },

    ['crack_baggy'] = {
        label = 'Crack Baggy',
        weight = 100,
    },

    ['cokebaggy'] = {
        label = 'Bag of Coke',
        weight = 100,
    },

    ['coke_brick'] = {
        label = 'Coke Brick',
        weight = 2000,
    },

    ['coke_small_brick'] = {
        label = 'Coke Package',
        weight = 1000,
    },

    ['xtcbaggy'] = {
        label = 'Bag of Ecstasy',
        weight = 100,
    },

    ['meth'] = {
        label = 'Methamphetamine',
        weight = 100,
    },

    ['oxy'] = {
        label = 'Oxycodone',
        weight = 100,
    },

    ['weed_ak47'] = {
        label = 'AK47 2g',
        weight = 200,
    },

    ['weed_ak47_seed'] = {
        label = 'AK47 Seed',
        weight = 1,
    },

    ['weed_skunk'] = {
        label = 'Skunk 2g',
        weight = 200,
    },

    ['weed_skunk_seed'] = {
        label = 'Skunk Seed',
        weight = 1,
    },

    ['weed_amnesia'] = {
        label = 'Amnesia 2g',
        weight = 200,
    },

    ['weed_amnesia_seed'] = {
        label = 'Amnesia Seed',
        weight = 1,
    },

    ['weed_og-kush'] = {
        label = 'OGKush 2g',
        weight = 200,
    },

    ['weed_og-kush_seed'] = {
        label = 'OGKush Seed',
        weight = 1,
    },

    ['weed_white-widow'] = {
        label = 'OGKush 2g',
        weight = 200,
    },

    ['weed_white-widow_seed'] = {
        label = 'White Widow Seed',
        weight = 1,
    },

    ['weed_purple-haze'] = {
        label = 'Purple Haze 2g',
        weight = 200,
    },

    ['weed_purple-haze_seed'] = {
        label = 'Purple Haze Seed',
        weight = 1,
    },

    ['weed_brick'] = {
        label = 'Weed Brick',
        weight = 2000,
    },

    ['weed_nutrition'] = {
        label = 'Plant Fertilizer',
        weight = 2000,
    },

    ['joint'] = {
        label = 'Joint',
        weight = 200,
    },

    ['rolling_paper'] = {
        label = 'Rolling Paper',
        weight = 0,
    },

    ['empty_weed_bag'] = {
        label = 'Empty Weed Bag',
        weight = 0,
    },

    ['firstaid'] = {
        label = 'First Aid',
        weight = 2500,
    },

    ['ifaks'] = {
        label = 'Individual First Aid Kit',
        weight = 2500,
    },

    ['painkillers'] = {
        label = 'Painkillers',
        weight = 400,
    },

    ['firework1'] = {
        label = '2Brothers',
        weight = 1000,
    },

    ['firework2'] = {
        label = 'Poppelers',
        weight = 1000,
    },

    ['firework3'] = {
        label = 'WipeOut',
        weight = 1000,
    },

    ['firework4'] = {
        label = 'Weeping Willow',
        weight = 1000,
    },

    ['steel'] = {
        label = 'Steel',
        weight = 100,
    },

    ['rubber'] = {
        label = 'Rubber',
        weight = 100,
    },

    ['metalscrap'] = {
        label = 'Metal Scrap',
        weight = 100,
    },

    ['iron'] = {
        label = 'Iron',
        weight = 100,
    },

    ['copper'] = {
        label = 'Copper',
        weight = 100,
    },

    ['aluminum'] = {
        label = 'Aluminium',
        weight = 100,
    },

    ['plastic'] = {
        label = 'Plastic',
        weight = 100,
    },

    ['glass'] = {
        label = 'Glass',
        weight = 100,
    },

    ['gatecrack'] = {
        label = 'Gatecrack',
        weight = 1000,
    },

    ['cryptostick'] = {
        label = 'Crypto Stick',
        weight = 100,
    },

    ['trojan_usb'] = {
        label = 'Trojan USB',
        weight = 100,
    },

    ['toaster'] = {
        label = 'Toaster',
        weight = 5000,
    },

    ['small_tv'] = {
        label = 'Small TV',
        weight = 100,
    },

    ['security_card_01'] = {
        label = 'Security Card A',
        weight = 100,
    },

    ['security_card_02'] = {
        label = 'Security Card B',
        weight = 100,
    },

    ['drill'] = {
        label = 'Drill',
        weight = 5000,
    },

    ['thermite'] = {
        label = 'Thermite',
        weight = 1000,
    },

    ['diving_gear'] = {
        label = 'Diving Gear',
        weight = 30000,
    },

    ['diving_fill'] = {
        label = 'Diving Tube',
        weight = 3000,
    },

    ['antipatharia_coral'] = {
        label = 'Antipatharia',
        weight = 1000,
    },

    ['dendrogyra_coral'] = {
        label = 'Dendrogyra',
        weight = 1000,
    },

    ['jerry_can'] = {
        label = 'Jerrycan',
        weight = 3000,
    },

    ['nitrous'] = {
        label = 'Nitrous',
        weight = 1000,
    },

    ['wine'] = {
        label = 'Wine',
        weight = 500,
    },

    ['grape'] = {
        label = 'Grape',
        weight = 10,
    },

    ['grapejuice'] = {
        label = 'Grape Juice',
        weight = 200,
    },

    ['coffee'] = {
        label = 'Coffee',
        weight = 200,
    },

    ['vodka'] = {
        label = 'Vodka',
        weight = 500,
    },

    ['whiskey'] = {
        label = 'Whiskey',
        weight = 200,
    },

    ['beer'] = {
        label = 'Beer',
        weight = 200,
    },

    ['sandwich'] = {
        label = 'Sandwich',
        weight = 200,
    },

    ['walking_stick'] = {
        label = 'Walking Stick',
        weight = 1000,
    },

    ['lighter'] = {
        label = 'Lighter',
        weight = 200,
    },

    ['binoculars'] = {
        label = 'Binoculars',
        weight = 800,
    },

    ['stickynote'] = {
        label = 'Sticky Note',
        weight = 0,
    },

    ['empty_evidence_bag'] = {
        label = 'Empty Evidence Bag',
        weight = 200,
    },

    ['filled_evidence_bag'] = {
        label = 'Filled Evidence Bag',
        weight = 200,
    },

    ['harness'] = {
        label = 'Harness',
        weight = 200,
    },

    ['handcuffs'] = {
        label = 'Handcuffs',
        weight = 200,
    },
    -- ── Mars drugs (mars_drugs) ── strain/quality live in metadata
    ['mars_weed_seed'] = {
        label = 'Cannabis Seed',
        weight = 5,
        description = 'Use it to plant (outdoors only).',
        client = { image = 'mars_seed.png' },
    },

    ['mars_weed_wet'] = {
        label = 'Wet Bud',
        weight = 40,
        description = 'Dry it on a drying rack.',
        client = { image = 'mars_weed_wet.png' },
    },

    ['mars_weed_dry'] = {
        label = 'Dry Bud',
        weight = 25,
        description = 'Pack it at the table with empty bags.',
        client = { image = 'mars_weed_dry.png' },
    },

    ['mars_weed_bag'] = {
        label = 'Bag of Weed',
        weight = 30,
        description = 'Ready to sell.',
        client = { image = 'mars_weed_bag.png' },
    },
    ['mars_seed'] = {
        label = 'Seed',
        weight = 5,
        description = 'Use it to plant (outdoors only).',
        client = { image = 'mars_seed.png' },
    },

    ['mars_joint'] = {
        label = 'Joint',
        weight = 5,
        description = 'Use it to smoke.',
        client = { image = 'mars_joint.png' },
    },

    ['mars_shroom_fresh'] = {
        label = 'Fresh Mushrooms',
        weight = 30,
        description = 'Dry them on a drying rack.',
        client = { image = 'mars_shroom_fresh.png' },
    },

    ['mars_shroom_dry'] = {
        label = 'Dried Mushrooms',
        weight = 15,
        description = 'Pack them at the table with empty bags.',
        client = { image = 'mars_shroom_dry.png' },
    },

    ['mars_shroom_bag'] = {
        label = 'Bag of Mushrooms',
        weight = 25,
        description = 'Use it to eat, or sell it.',
        client = { image = 'mars_shroom_bag.png' },
    },

    ['mars_coca_leaf'] = {
        label = 'Coca Leaf',
        weight = 20,
        description = 'Process it at the table with chemicals and bags.',
        client = { image = 'mars_coca_leaf.png' },
    },

    ['mars_cocaine_bag'] = {
        label = 'Bag of Cocaine',
        weight = 15,
        description = 'Use it, or sell it.',
        client = { image = 'mars_cocaine_bag.png' },
    },

    ['mars_chemicals'] = {
        label = 'Chemicals',
        weight = 500,
        description = 'Needed to turn coca leaves into cocaine.',
        client = { image = 'mars_chemicals.png' },
    },
    -- ── Pawn shop goods (mars_pawnshop) ──
    ['laptop']       = { label = 'Laptop',        weight = 2000, description = 'Worth something at the pawn shop.' },
    ['tablet']       = { label = 'Tablet',        weight = 700,  description = 'Worth something at the pawn shop.' },
    ['iphone']       = { label = 'iPhone',        weight = 200,  description = 'Worth something at the pawn shop.' },
    ['samsungphone'] = { label = 'Samsung Phone', weight = 200,  description = 'Worth something at the pawn shop.' },
    ['microwave']    = { label = 'Microwave',     weight = 8000, description = 'Heavy, but the pawn shop buys it.' },
    ['painting']     = { label = 'Painting',      weight = 3000, description = 'Could be valuable.' },

    -- grow pots (single use) and grow lamp – mars_drugs
    ['mars_pot_plastic'] = { label = 'Plastic Pot', weight = 400, stack = true, description = 'Empty grow pot. Needed to plant a seed. Single use.', client = { image = 'mars_pot_plastic.png' } },
    ['mars_pot_fabric']  = { label = 'Fabric Pot',  weight = 300, stack = true, description = 'Empty grow pot. Water lasts longer. Single use.', client = { image = 'mars_pot_fabric.png' } },
    ['mars_pot_smart']   = { label = 'Smart Pot',   weight = 600, stack = true, description = 'Empty grow pot. Water lasts longer and +15% harvest. Single use.', client = { image = 'mars_pot_smart.png' } },
    ['mars_grow_lamp']   = { label = 'Grow Lamp',   weight = 3000, stack = true, description = 'Place it next to your plants so they grow at night (up to 4 plants).', client = { image = 'mars_grow_lamp.png' } },

    -- Tool Master scrapyard + Mars Tablet (T-1)
    ['mars_tablet']          = { label = 'Work Tablet',         weight = 800,   stack = false, description = 'Your job apps. Use it to open.' },
    ['car_door']             = { label = 'Car Door',            weight = 15000, stack = true, description = 'A car part. Mechanics and the scrapyard buy it.' },
    ['car_wheel']            = { label = 'Car Wheel',           weight = 8000,  stack = true, description = 'A car part. Mechanics and the scrapyard buy it.' },
    ['car_hood']             = { label = 'Car Hood',            weight = 12000, stack = true, description = 'A car part. Mechanics and the scrapyard buy it.' },
    ['car_battery']          = { label = 'Car Battery',         weight = 6000,  stack = true, description = 'A car part. Mechanics and the scrapyard buy it.' },
    ['car_engine']           = { label = 'Engine Block',        weight = 30000, stack = true, description = 'A heavy car part. Mechanics and the scrapyard buy it.' },
    ['catalytic_converter']  = { label = 'Catalytic Converter', weight = 4000,  stack = true, description = 'Worth a lot at the scrapyard: there is platinum inside.' },
    ['platinum_dust']        = { label = 'Platinum Dust',       weight = 100,   stack = true, description = 'Precious metal from recycled catalytic converters.' },
    ['mechanic_toolbox']     = { label = 'Mechanic Toolbox',    weight = 5000,  stack = false, description = 'Tools to take car parts off. Wears out after 20 parts.' },
    ['angle_grinder']        = { label = 'Angle Grinder',       weight = 3000,  stack = false, description = 'Cuts through metal. Loud. Wears out after 10 cuts.' },
    -- chop shop (spec T-2)
    ['signal_scanner']       = { label = 'Signal Scanner',      weight = 600,   stack = false, close = true, description = 'Picks up car key signals through walls. Use it near the house.' },
    ['chop_key']             = { label = 'Cloned Car Key',      weight = 50,    stack = false, description = 'Only opens one car.' },
}
