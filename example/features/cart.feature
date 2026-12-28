Feature: A shopping cart kept in a file

  Background:
    Given an empty folder

  @ID-CART-01 @smoke
  Scenario: Adding an item writes the cart file
    When I run "add apple 2"
    Then the exit code is 0
    And stdout is "added 2 apple"
    And the cart file is:
      """
      apple 2
      """

  @ID-CART-02
  Scenario: Showing a cart that was there already
    Given the cart file contains:
      """
      apple 3
      bread 1
      """
    When I run "show"
    Then the exit code is 0
    And stdout is:
      """
      apple 3
      bread 1
      total 450
      """
    And a picture of the cart is attached

  @ID-CART-03
  Scenario Outline: Refused changes leave the cart alone
    Given the cart file contains:
      """
      apple 2
      """
    When I run "<command>"
    Then the exit code is <code>
    And stderr contains "<message>"
    And the cart file is:
      """
      apple 2
      """

    Examples:
      | command        | code | message                  |
      | remove apple 3 | 1    | does not hold that many  |
      | add apple 98   | 1    | at most 99               |
      | add kiwi 1     | 1    | unknown item kiwi        |
      | add apple 0    | 1    | at least 1               |
      | add apple lots | 2    | usage                    |
      | eat apple      | 2    | usage                    |

  @ID-CART-04
  Scenario: A damaged cart file is reported
    Given the cart file contains:
      """
      apple many
      """
    When I run "show"
    Then the exit code is 1
    And stderr contains "damaged"

  @ID-CART-05
  Scenario: Two commands in a row share the file
    When I run "add pear 5"
    And I run "remove pear 2"
    Then the exit code is 0
    And the cart file is:
      """
      pear 3
      """

  @ID-CART-06
  Scenario: A named cart file is used instead of cart.txt
    When I run "--file other.txt add bread 1"
    Then the exit code is 0
    And the file "other.txt" contains "bread 1"
    And there is no file "cart.txt"
