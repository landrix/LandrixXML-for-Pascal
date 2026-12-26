<?xml version="1.0"?>
<!-- distinct-values() of numbers, dates and durations of mixed types -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="#all">
  <xsl:output method="xml" indent="no" omit-xml-declaration="yes"/>
  <xsl:template match="/">
    <out>
      <a><xsl:value-of select="distinct-values((1, 1.0, 1e0, xs:float(1), 1.5, 1.50, 15e-1, 2))"/></a>
      <b><xsl:value-of select="distinct-values((0.1, 1e-1, xs:float('0.1'), 0.10))"/></b>
      <c><xsl:value-of select="distinct-values((xs:double('NaN'), xs:float('NaN'), 0, -0e0, xs:double('INF'), xs:float('INF')))"/></c>
      <d><xsl:value-of select="distinct-values((12345678901234567890, 12345678901234567891, 12345678901234567890.0))"/></d>
      <f><xsl:value-of select="distinct-values((xs:dateTime('2020-01-01T12:00:00Z'), xs:dateTime('2020-01-01T13:00:00+01:00'),
        xs:dateTime('2020-01-01T12:00:00'), xs:date('2020-01-01'), xs:date('2020-01-01Z')))"/></f>
      <g><xsl:value-of select="distinct-values((xs:duration('P1Y'), xs:yearMonthDuration('P12M'), xs:dayTimeDuration('P1D'),
        xs:dayTimeDuration('PT24H'), xs:duration('P0M'), xs:dayTimeDuration('PT0S')))"/></g>
      <h><xsl:value-of select="distinct-values((xs:gYear('2020'), xs:gYear('2020Z'), xs:gDay('---01'), true(), xs:boolean('1'),
        xs:hexBinary('0a'), xs:hexBinary('0A'), 'a', xs:untypedAtomic('a'), xs:anyURI('a'), '1', 1))"/></h>
      <i><xsl:value-of select="count(distinct-values((1 to 3000) ! (., . * 1.5, xs:date('2020-01-01') + . * xs:dayTimeDuration('P1D'))))"/></i>
      <j><xsl:value-of select="count(distinct-values((1 to 1000) ! (. * 0.1, . * 1e-1, xs:float(. * 0.1))))"/></j>
    </out>
  </xsl:template>
</xsl:stylesheet>
