# =============================================================================
# SCRIPT TO DISABLE ASUS BLOATWARE AND TWEAK POWER SETTINGS
#
# !! REQUIRES ADMIN PRIVILEGES TO RUN !!
# =============================================================================

# Step 0: Check for Administrator Privileges
if (-NOT ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Warning "This script must be run as Administrator."
    Write-Warning "Please re-launch your PowerShell terminal as an Administrator and try again."
    # Pause to allow user to read the message
    if ($Host.Name -eq "ConsoleHost") {
        Read-Host -Prompt "Press Enter to exit"
    }
    return # Stop the script
}

Write-Host "Running with Administrator privileges. Starting script..." -ForegroundColor Green

# -----------------------------------------------------------------------------
# Step 1: Disable ASUS Optimization Task Scheduler Jobs
# -----------------------------------------------------------------------------
Write-Host "Step 1: Disabling ASUS Scheduled Tasks..." -ForegroundColor Cyan
try {
    $taskNamePattern = "ASUS"
    $tasks = Get-ScheduledTask | Where-Object { $_.TaskName -like "*$taskNamePattern*" }

    if ($tasks) {
        foreach ($task in $tasks) {
            Write-Host "  Disabling Task: $($task.TaskName)"
            Disable-ScheduledTask -TaskName $task.TaskName -ErrorAction Stop
        }
        Write-Host "  Finished disabling ASUS tasks." -ForegroundColor Green
    } else {
        Write-Host "  No scheduled tasks found with '$taskNamePattern' in the name." -ForegroundColor Yellow
    }
} catch {
    Write-Error "An error occurred in Step 1 (Tasks): $_"
}

# -----------------------------------------------------------------------------
# Step 2: Stop and Disable Asus Optimization Services
# -----------------------------------------------------------------------------
Write-Host "Step 2: Stopping and Disabling ASUS Services..." -ForegroundColor Cyan
try {
    $serviceNamePattern = "Asus Optimization" # Note: Searching DisplayName, not Name
    # FIX: Was searching $_.Name, changed to $_.DisplayName
    $services = Get-Service | Where-Object { $_.DisplayName -like "*$serviceNamePattern*" }

    if ($services) {
        foreach ($service in $services) {
            Write-Host "  Found service: $($service.DisplayName) ($($service.Name))"
            
            # Stop the service if it's running
            if ($service.Status -eq "Running") {
                Write-Host "    Stopping service..."
                Stop-Service -Name $service.Name -Force -ErrorAction SilentlyContinue
            }
            
            # Disable the service
            Write-Host "    Setting startup type to 'Disabled'..."
            Set-Service -Name $service.Name -StartupType Disabled -ErrorAction Stop
        }
        Write-Host "  Finished stopping and disabling ASUS services." -ForegroundColor Green
    } else {
        Write-Host "  No services found with '$serviceNamePattern' in the DisplayName." -ForegroundColor Yellow
    }
} catch {
    Write-Error "An error occurred in Step 2 (Services): $_"
}


# -----------------------------------------------------------------------------
# Step 3: Modify Power Settings Registry Key (Un-hide "Hibernate after")
# -----------------------------------------------------------------------------
Write-Host "Step 3: Modifying registry to un-hide 'Hibernate after' setting..." -ForegroundColor Cyan
try {
    # This key is for: Sleep -> Hibernate after
    # SUB_SLEEP (238C9FA8-0AAD-41ED-83F4-97BE242C8F20)
    # HIBERNATEIDLE (7bc4a2f9-d8fc-4469-b07b-33eb785aaca0)
    $regKeyPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\238C9FA8-0AAD-41ED-83F4-97BE242C8F20\7bc4a2f9-d8fc-4469-b07b-33eb785aaca0"
    $regValueName = "Attributes"
    $regValue = 2 # 1 = Hidden, 2 = Unhidden

    # IMPROVEMENT: Check if the key exists before trying to set it
    if (Test-Path $regKeyPath) {
        Set-ItemProperty -Path $regKeyPath -Name $regValueName -Value $regValue -ErrorAction Stop
        Write-Host "  Registry key modified successfully." -ForegroundColor Green
    } else {
        Write-Warning "  Registry path not found. Skipping: $regKeyPath"
    }
} catch {
    Write-Error "An error occurred in Step 3 (Registry): $_"
}

# -----------------------------------------------------------------------------
# Step 4: Disable sleep and monitor timeouts (AC & DC)
# -----------------------------------------------------------------------------
Write-Host "Step 4: Setting sleep and monitor timeouts to 'Never'..." -ForegroundColor Cyan
try {
    # 0 = Never
    Write-Host "  Setting Standby (Sleep) timeout to 'Never' (AC)..."
    & powercfg.exe -change -standby-timeout-ac 0
    Write-Host "  Setting Standby (Sleep) timeout to 'Never' (DC)..."
    & powercfg.exe -change -standby-timeout-dc 0
    Write-Host "  Setting Monitor timeout to 'Never' (AC)..."
    & powercfg.exe -change -monitor-timeout-ac 0
    Write-Host "  Setting Monitor timeout to 'Never' (DC)..."
    & powercfg.exe -change -monitor-timeout-dc 0
    Write-Host "  Sleep and monitor timeouts set." -ForegroundColor Green
} catch {
    Write-Error "An error occurred in Step 4 (powercfg timeouts): $_"
}

# -----------------------------------------------------------------------------
# Step 5: Set active power plan to "Balanced"
# -----------------------------------------------------------------------------
Write-Host "Step 5: Setting active power plan to 'Balanced'..." -ForegroundColor Cyan
try {
    $desiredPlanName = "Balanced"
    
    # Get all power plans
    $powerPlans = powercfg /list
    
    # IMPROVEMENT: Use a robust regex to find the GUID, not fragile string splitting
    $desiredPlan = $powerPlans | Where-Object { $_ -like "*($desiredPlanName)*" }
    
    if ($desiredPlan -and ($desiredPlan -match "GUID: ([a-f0-9-]+)")) {
        $guid = $matches[1]
        Write-Host "  Found '$desiredPlanName' plan. GUID: $guid"
        
        # Set the active power plan
        & powercfg.exe /setactive $guid
        Write-Host "  Power plan successfully set to: $desiredPlanName" -ForegroundColor Green
    } else {
        Write-Host "  Power plan '$desiredPlanName' not found." -ForegroundColor Yellow
    }
} catch {
    Write-Error "An error occurred in Step 5 (Power Plan): $_"
}

# -----------------------------------------------------------------------------
# Step 6: Modify Lid Close Behavior to "Do Nothing"
# -----------------------------------------------------------------------------
# FIX: Replaced incorrect registry edit with the correct powercfg commands
Write-Host "Step 6: Setting Lid Close Action to 'Do Nothing'..." -ForegroundColor Cyan
try {
    $scheme = "SCHEME_CURRENT" # Apply to the currently active power plan
    $subgroup = "SUB_BUTTONS"   # Subgroup for button actions
    $setting = "LIDCLOSEACTION" # The setting we want to change
    $value = 0                  # 0 = Do Nothing, 1 = Sleep, 2 = Hibernate, 3 = Shut down
    
    Write-Host "  Setting Lid Close Action (AC) to 'Do Nothing'..."
    & powercfg.exe -setacvalueindex $scheme $subgroup $setting $value
    
    Write-Host "  Setting Lid Close Action (DC) to 'Do Nothing'..."
    & powercfg.exe -setdcvalueindex $scheme $subgroup $setting $value
    
    Write-Host "  Lid close behavior set." -ForegroundColor Green
    
    # Bonus: Apply the changes immediately
    & powercfg.exe /setactive (powercfg /getactivescheme -Guid)
    Write-Host "  Applied changes to current power scheme."

} catch {
    Write-Error "An error occurred in Step 6 (Lid Close): $_"
}

# -----------------------------------------------------------------------------
Write-Host ""
Write-Host "======================================"
Write-Host "Script processing complete." -ForegroundColor Green
Write-Host "======================================"