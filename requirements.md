# Introduction

The app should be responsible for keeping track of the budget we have this month and that will help give reports about our analysis or statistics about the budget and what we spent and what category we spent in etc.


# Functional requirements


## Main Page FR-01

The app should have a main page which contains two buttons:
1. For creating a new month session
2. For creating or for making entries for the current session

## Entries Page FR-02

the app should contain an entries page after the user has clicked on making a new entry for the current session. This should help the user enter entries in terms of the budget for each category, the total budget and the income the user has and how much is it and from which category it is?

Categories for expenses should include:
1. Cellular
2. Groceries
3. Health/medical
4. Restaurants
5. Transportation
6. Personal
7. Utilities
8. Charity

Categories for income should include:
1. Savings 
2. Paycheck 



## Database FR-03

- The database should keep track of each month's session and this is linked to a table of entries for the transactions that the user made.
- The database also should be triggered when the user makes a new entry so that the budget for a certain session is affected
- Once a user is in a certain session, all the entries that he makes are reflected on the current session and not in any other session

## Statistics Page FR-04

The app should contain a statistics page which has these three things:
1. The apply chart for the categories and percentage for each category colored
2. The total amount of budget remaining
3. The total amount of budget remaining for each category
4. the top three categories in terms of expenses, and how much was spent



## FR-05

Add the ability to write mathematical expressions when making entries

## FR-06 

The user should be able to view and confirm how much percentage is remaining in the current category when making an expense entry. 

# Non-functional requirements


## NFR-01

The app should utilize SQLite for the database.

## NFR-02

The app should be developed using Swift for iOS

## NFR-03

The application server is going to be on the Mac I'm using and the client is my iPhone.

## NFR-04

extensive documentation for how the app can be used and the server could be configured and started should be provided in a.md file.

