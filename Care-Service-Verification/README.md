# ElderCare Registry Smart Contract

## Overview

ElderCare Registry is a decentralized elderly care coordination protocol built on the Stacks blockchain. The smart contract enables verified caregivers to register their services, elderly clients to schedule appointments, manage secure STX token payments, and collect verified service reviews with dynamic rating systems.

## Features

### Core Functionality

- **Caregiver Registration**: Professional caregivers can register with credentials, service specialties, and hourly rates
- **Senior Client Profiles**: Elderly clients can create profiles with medical notes and emergency contacts
- **Appointment Booking**: Seniors can book care appointments with verified caregivers
- **Payment Processing**: Secure STX token transfers between clients and caregivers
- **Review System**: Post-service ratings and reviews with automatic rating calculations
- **Emergency Contact Support**: Designated emergency contacts can make payments on behalf of seniors

### Service Categories

The platform supports six types of care services:

1. Medical Care
2. Companionship
3. Housekeeping
4. Meal Preparation
5. Transportation
6. Personal Care

### Appointment Lifecycle

Appointments progress through four states:

1. Scheduled
2. In Progress
3. Completed
4. Cancelled

## Key Functions

### Caregiver Functions

**register-caregiver**
```clarity
(register-caregiver (provider-name (string-ascii 100)) 
                    (service-specialties (list 10 uint)) 
                    (hourly-rate-param uint))
```
Registers a new caregiver with name, service types, and hourly rate.

**update-caregiver-rate**
```clarity
(update-caregiver-rate (new-hourly-rate uint))
```
Updates the caregiver's hourly service rate.

**verify-caregiver**
```clarity
(verify-caregiver (caregiver-param principal))
```
Admin-only function to verify caregiver credentials.

### Senior Client Functions

**register-senior**
```clarity
(register-senior (client-name (string-ascii 100))
                 (emergency-contact-param principal)
                 (medical-notes-param (string-ascii 500))
                 (preferred-services (list 10 uint)))
```
Registers an elderly client with profile information and emergency contact.

**update-emergency-contact**
```clarity
(update-emergency-contact (new-contact-param principal))
```
Updates the emergency contact for a senior client.

### Appointment Functions

**book-appointment**
```clarity
(book-appointment (caregiver-param principal)
                  (service-type-param uint)
                  (scheduled-timestamp uint)
                  (duration-hours-param uint)
                  (notes-param (string-ascii 200)))
```
Books a care appointment with specified details and calculates total cost.

**cancel-appointment**
```clarity
(cancel-appointment (appointment-id-param uint))
```
Cancels a scheduled appointment before it starts.

**advance-appointment-status**
```clarity
(advance-appointment-status (appointment-id-param uint) (new-status uint))
```
Updates appointment status through its lifecycle (caregiver only).

### Payment Functions

**pay-for-appointment**
```clarity
(pay-for-appointment (appointment-id-param uint))
```
Processes STX payment from senior to caregiver.

**pay-for-appointment-as-emergency**
```clarity
(pay-for-appointment-as-emergency (appointment-id-param uint) (senior-param principal))
```
Allows emergency contact to pay on behalf of senior.

### Review Functions

**submit-service-review**
```clarity
(submit-service-review (appointment-id-param uint)
                       (rating-param uint)
                       (review-text-param (string-ascii 300)))
```
Submits a review after appointment completion with 1-5 star rating.

## Read-Only Functions

- `get-caregiver-profile`: Retrieves caregiver profile information
- `get-senior-profile`: Retrieves senior client profile
- `get-appointment`: Retrieves appointment details
- `get-payment-record`: Retrieves payment transaction details
- `get-service-review`: Retrieves review details
- `get-appointment-payment-status`: Checks payment status for appointment
- `get-senior-emergency-contact`: Retrieves emergency contact information
- `get-platform-statistics`: Returns aggregate platform metrics

## Validation Rules

### Input Constraints

- Name length: 1-100 characters
- Hourly rate: 1-10,000 STX
- Service duration: 1-24 hours
- Rating scale: 1-5 stars
- Medical notes: Maximum 500 characters
- Appointment notes: Maximum 200 characters
- Review text: 1-300 characters

### Business Rules

- Appointments can only be scheduled for future timestamps
- Only scheduled appointments can be cancelled
- Reviews can only be submitted for completed appointments
- Payment can only be processed once per appointment
- Emergency contacts must be different from the senior's principal
- Caregivers must be registered before booking appointments

## Error Codes

- `ERR-UNAUTHORIZED-ACCESS (u100)`: Caller lacks permission
- `ERR-INVALID-CARE-PROVIDER (u101)`: Caregiver not found or invalid
- `ERR-INVALID-SERVICE-TYPE (u102)`: Service type not recognized
- `ERR-APPOINTMENT-NOT-FOUND (u103)`: Appointment ID does not exist
- `ERR-APPOINTMENT-ALREADY-EXISTS (u104)`: Duplicate appointment ID
- `ERR-INSUFFICIENT-FUNDS (u105)`: Insufficient STX balance
- `ERR-INVALID-TIMESTAMP (u106)`: Timestamp not in future
- `ERR-APPOINTMENT-CANNOT-BE-CANCELLED (u107)`: Appointment already started
- `ERR-INVALID-RATING (u108)`: Rating outside 1-5 range
- `ERR-PAYMENT-ALREADY-PROCESSED (u109)`: Payment already completed
- `ERR-SERVICE-NOT-COMPLETED (u110)`: Service not yet finished
- `ERR-INVALID-INPUT (u111)`: General input validation failure
- `ERR-INVALID-NAME (u112)`: Name length invalid
- `ERR-INVALID-RATE (u113)`: Hourly rate out of range
- `ERR-INVALID-DURATION (u114)`: Duration out of acceptable range

## Security Features

- Role-based access control for sensitive operations
- Payment state tracking to prevent double-spending
- Emergency contact verification for proxy payments
- Appointment status validation before state transitions
- Comprehensive input validation on all parameters

## Data Storage

The contract uses multiple maps to store:

- Caregiver professional profiles
- Senior client profiles with medical information
- Appointment records and lifecycle states
- Payment transaction history
- Service reviews and ratings
- Emergency contact index for quick lookup
- Payment state to prevent duplicates

## Usage Example

1. Caregiver registers with services and rates
2. Admin verifies caregiver credentials
3. Senior registers with profile and emergency contact
4. Senior books appointment with caregiver
5. Caregiver updates status to "in-progress" then "completed"
6. Senior processes payment via STX transfer
7. Senior submits review and rating
8. Caregiver's average rating automatically updates

## Admin Functions

The contract deployer (ADMIN-ADDRESS) has special privileges:

- Verify caregiver credentials
- Access to all platform statistics