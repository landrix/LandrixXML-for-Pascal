<?xml version="1.0"?>
<!-- Grouping keys and key values that are dates and times: a value without
     a time zone has the implicit one, as in eq. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="#all">
  <xsl:output indent="yes"/>
  <xsl:variable name="dateTime" select="(xs:dateTime('2026-01-01T12:00:00'), adjust-dateTime-to-timezone(xs:dateTime('2026-01-01T12:00:00')), xs:dateTime('2026-01-01T13:00:00+01:00'), xs:dateTime('2026-01-01T24:00:00'), xs:dateTime('2026-01-02T00:00:00'))"/>
  <xsl:variable name="date" select="(xs:date('2026-01-01'), adjust-date-to-timezone(xs:date('2026-01-01')), xs:date('2026-01-01+14:00'), xs:date('2026-01-01-10:00'))"/>
  <xsl:variable name="time" select="(xs:time('04:00:00Z'), xs:time('23:00:00-05:00'), xs:time('04:00:00'), adjust-time-to-timezone(xs:time('04:00:00')), xs:time('05:00:00+01:00'))"/>
  <xsl:variable name="gregorian" select="(xs:gYear('2026'), xs:gYear('2026Z'), xs:gYear('2026+01:00'), xs:gMonthDay('--01-01'), xs:gMonthDay('--01-01Z'), xs:gYearMonth('2026-01'), xs:gYearMonth('2026-01+00:00'), xs:gDay('---30-12:00'), xs:gDay('---31+12:00'), xs:gDay('---31'), xs:gMonthDay('--02-29+14:00'), xs:gMonthDay('--02-28-10:00'), xs:gMonth('--12'), xs:gMonth('--12Z'), xs:gYear('-0044'), xs:gYear('-0044Z'))"/>
  <xsl:key name="at" match="e" use="xs:dateTime(@at)"/>
  <xsl:key name="on" match="e" use="xs:date(@on)"/>
  <xsl:variable name="tree">
    <e at="2026-12-23T10:00:00" on="2026-12-23"/>
    <e at="2026-12-23T11:00:00+01:00" on="2026-12-23Z"/>
    <e at="2026-12-23T10:00:00-01:00" on="2026-12-23+01:00"/>
  </xsl:variable>
  <xsl:template match="/">
    <out>
      <dateTime>
        <xsl:for-each-group select="$dateTime" group-by=".">
          <group key="{current-grouping-key()}" count="{count(current-group())}"/>
        </xsl:for-each-group>
        <xsl:for-each-group select="$dateTime" group-adjacent=".">
          <adjacent count="{count(current-group())}"/>
        </xsl:for-each-group>
      </dateTime>
      <date>
        <xsl:for-each-group select="$date" group-by=".">
          <group key="{current-grouping-key()}" count="{count(current-group())}"/>
        </xsl:for-each-group>
        <xsl:for-each-group select="$date" group-adjacent=".">
          <adjacent count="{count(current-group())}"/>
        </xsl:for-each-group>
      </date>
      <time>
        <xsl:for-each-group select="$time" group-by=".">
          <group key="{current-grouping-key()}" count="{count(current-group())}"/>
        </xsl:for-each-group>
        <xsl:for-each-group select="$time" group-adjacent=".">
          <adjacent count="{count(current-group())}"/>
        </xsl:for-each-group>
      </time>
      <gregorian>
        <xsl:for-each-group select="$gregorian" group-by=".">
          <group key="{current-grouping-key()}" count="{count(current-group())}"/>
        </xsl:for-each-group>
        <xsl:for-each-group select="$gregorian" group-adjacent=".">
          <adjacent count="{count(current-group())}"/>
        </xsl:for-each-group>
      </gregorian>
      <keys at="{count(key('at', xs:dateTime('2026-12-23T10:00:00Z'), $tree))}"
        at-none="{count(key('at', xs:dateTime('2026-12-23T10:00:00'), $tree))}"
        on="{count(key('on', xs:date('2026-12-23'), $tree))}" on-zone="{count(key('on', xs:date('2026-12-23+00:00'), $tree))}"/>
    </out>
  </xsl:template>
</xsl:stylesheet>
