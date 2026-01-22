# Fleet Maintenance Manager Smart Contract

## Overview

The Fleet Maintenance Manager is a smart contract built for the Stacks blockchain that provides comprehensive fleet management capabilities. It enables vehicle registration, odometer tracking, maintenance scheduling, and service history management with automated maintenance alerts based on configurable mileage and time thresholds.

## Features

- Vehicle registration and management
- Automated maintenance scheduling based on mileage and time intervals
- Service record tracking and history
- Configurable service types with default intervals
- Vehicle status management (active, maintenance, inactive)
- Cost estimation for various service types
- Owner-based access control

## Contract Architecture

### Data Structures

**Vehicles Map**
- Stores comprehensive vehicle information including owner, make, model, year, current mileage, service intervals, and operational status
- Indexed by unique vehicle ID

**Maintenance Records Map**
- Tracks all maintenance appointments and completed services
- Includes service type, scheduled/completed blocks, costs, notes, and status
- Indexed by unique maintenance ID

**Service Configurations Map**
- Defines default maintenance intervals and priorities for different service types
- Indexed by service type name

### Constants and Limits

- Maximum vehicle ID: 1,000,000
- Maximum maintenance ID: 1,000,000
- Maximum odometer reading: 10,000,000
- Valid year range: 1900-2030
- Maximum service cost: 1,000,000
- Maximum mileage interval: 200,000
- Maximum days interval: 7,300 (20 years)
- Maximum priority level: 5

## Public Functions

### register-vehicle

Registers a new vehicle in the fleet system.

**Parameters:**
- `make` (string-ascii 50): Vehicle manufacturer
- `model` (string-ascii 50): Vehicle model
- `year` (uint): Manufacturing year
- `starting-mileage` (uint): Current odometer reading
- `mileage-interval` (uint): Miles between maintenance
- `time-interval` (uint): Blocks between maintenance

**Returns:** Vehicle ID (uint)

**Validation:**
- Make and model must be non-empty
- Year must be between 1900 and 2030
- Starting mileage must be valid
- Intervals must be within acceptable ranges

### update-mileage

Updates vehicle odometer reading and evaluates maintenance requirements.

**Parameters:**
- `vehicle-id` (uint): Target vehicle identifier
- `new-mileage` (uint): Updated odometer reading

**Returns:** Boolean success indicator

**Access:** Vehicle owner only

**Behavior:** Automatically triggers maintenance scheduling if thresholds are met

### update-vehicle-status

Changes the operational status of a vehicle.

**Parameters:**
- `vehicle-id` (uint): Target vehicle identifier
- `new-status` (string-ascii 20): New status ("active", "maintenance", or "inactive")

**Returns:** Boolean success indicator

**Access:** Vehicle owner or contract owner

### schedule-maintenance

Creates a new maintenance appointment for a vehicle.

**Parameters:**
- `vehicle-id` (uint): Target vehicle identifier
- `service-type` (string-ascii 50): Type of service needed
- `scheduled-block` (uint): Block height for scheduled service

**Returns:** Maintenance record ID (uint)

**Access:** Vehicle owner or contract owner

**Validation:**
- Vehicle cannot already be in maintenance status
- Scheduled block must be in the future

### complete-maintenance

Marks a scheduled maintenance as completed with details.

**Parameters:**
- `maintenance-id` (uint): Maintenance record identifier
- `total-cost` (uint): Service cost
- `service-notes` (string-ascii 500): Service details and notes

**Returns:** Boolean success indicator

**Access:** Vehicle owner or contract owner

**Behavior:**
- Updates maintenance record status to "completed"
- Updates vehicle's last service information
- Sets vehicle status back to "active"

### cancel-maintenance

Cancels a scheduled maintenance appointment.

**Parameters:**
- `maintenance-id` (uint): Maintenance record identifier

**Returns:** Boolean success indicator

**Access:** Vehicle owner or contract owner

**Validation:** Can only cancel scheduled (not completed) maintenance

### set-service-config

Configures default intervals for a service type (contract owner only).

**Parameters:**
- `service-type` (string-ascii 50): Service type name
- `mileage-interval` (uint): Default miles between services
- `time-interval` (uint): Default blocks between services
- `priority` (uint): Service priority level (1-5)

**Returns:** Boolean success indicator

**Access:** Contract owner only

## Read-Only Functions

### get-vehicle

Retrieves complete vehicle information by ID.

**Parameters:**
- `vehicle-id` (uint): Vehicle identifier

**Returns:** Vehicle data or none

### get-maintenance

Retrieves maintenance record by ID.

**Parameters:**
- `maintenance-id` (uint): Maintenance record identifier

**Returns:** Maintenance record data or none

### get-service-config

Retrieves service configuration by type.

**Parameters:**
- `service-type` (string-ascii 50): Service type name

**Returns:** Service configuration data or none

### needs-maintenance

Checks if a vehicle requires maintenance based on configured intervals.

**Parameters:**
- `vehicle-id` (uint): Vehicle identifier

**Returns:** Boolean indicating maintenance need

**Logic:** Returns true if either mileage or time interval threshold has been exceeded

### estimate-cost

Provides a base cost estimate for a service type.

**Parameters:**
- `vehicle-id` (uint): Vehicle identifier
- `service-type` (string-ascii 50): Service type name

**Returns:** Estimated cost (uint)

**Base Estimates:**
- Oil change: 50
- Tire rotation: 80
- Brake inspection: 150
- Transmission service: 300
- Other services: 100

### get-vehicles-needing-service

Returns guidance for querying vehicles needing maintenance.

**Returns:** Message directing to off-chain indexing

### get-vehicle-history

Returns guidance for querying vehicle maintenance history.

**Parameters:**
- `vehicle-id` (uint): Vehicle identifier

**Returns:** Message directing to off-chain indexing

## Pre-configured Service Types

The contract initializes with the following service configurations:

1. **Oil Change**
   - Mileage interval: 5,000 miles
   - Time interval: 90 blocks
   - Priority: 1 (high)

2. **Tire Rotation**
   - Mileage interval: 7,500 miles
   - Time interval: 180 blocks
   - Priority: 2 (medium)

3. **Brake Inspection**
   - Mileage interval: 12,000 miles
   - Time interval: 365 blocks
   - Priority: 1 (high)

4. **Transmission Service**
   - Mileage interval: 30,000 miles
   - Time interval: 730 blocks
   - Priority: 2 (medium)

## Error Codes

- `u100`: Unauthorized access
- `u101`: Vehicle not found
- `u102`: Invalid vehicle data
- `u103`: Maintenance record not found
- `u104`: Invalid maintenance data
- `u105`: Duplicate record
- `u106`: Invalid threshold
- `u107`: Already completed
- `u108`: Invalid date
- `u109`: Vehicle currently in maintenance
- `u110`: Invalid status
- `u111`: Invalid ID
- `u112`: Invalid mileage

## Usage Example

```clarity
;; Register a new vehicle
(contract-call? .fleet-maintenance register-vehicle 
  "Toyota" 
  "Camry" 
  u2020 
  u50000 
  u5000 
  u90)

;; Update mileage (triggers maintenance check)
(contract-call? .fleet-maintenance update-mileage u1 u55000)

;; Schedule maintenance
(contract-call? .fleet-maintenance schedule-maintenance 
  u1 
  "oil-change" 
  u1000)

;; Complete maintenance
(contract-call? .fleet-maintenance complete-maintenance 
  u1 
  u45 
  "Changed oil and filter")

;; Check if maintenance is needed
(contract-call? .fleet-maintenance needs-maintenance u1)
```

## Security Considerations

- All vehicle modifications require owner authorization
- Contract owner has administrative privileges for status updates and service configurations
- Mileage can only be increased, never decreased
- Maintenance records are immutable once completed
- Vehicle must not be in maintenance status to schedule new maintenance

## Limitations

- Historical queries require off-chain indexing due to blockchain constraints
- Block height is used as a time proxy (consider block production rate)
- Cost estimates are basic and do not account for vehicle-specific factors
- No payment handling included (costs are recorded only)