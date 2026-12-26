<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="#all">
<!-- xsl:number value above 2147483647 and above 9223372036854775807 -->
<xsl:output method="text"/>
<xsl:template match="/">
  <xsl:for-each select="3000000000, 2147483648, 9223372036854775807, 123456789012345678901234567890, 1e10, 1e30, 2147483647.5, xs:float(3e10)">
    <xsl:text> </xsl:text><xsl:number value="." />
  </xsl:for-each>
  <xsl:text>&#10;</xsl:text>
  <xsl:for-each select="3000000000, 2147483648, 9223372036854775807, 123456789012345678901234567890, 1e10, 1e30, 2147483647.5, xs:float(3e10)">
    <xsl:text> </xsl:text><xsl:number value="." grouping-separator="." grouping-size="3"/>
  </xsl:for-each>
  <xsl:text>&#10;</xsl:text>
  <xsl:for-each select="3000000000, 2147483648, 9223372036854775807, 123456789012345678901234567890, 1e10, 1e30, 2147483647.5, xs:float(3e10)">
    <xsl:text> </xsl:text><xsl:number value="." format="0000000000000"/>
  </xsl:for-each>
  <xsl:text>&#10;</xsl:text>
  <xsl:for-each select="3000000000, 2147483648, 9223372036854775807, 123456789012345678901234567890, 1e10, 1e30, 2147483647.5, xs:float(3e10)">
    <xsl:text> </xsl:text><xsl:number value="." format="a"/>
  </xsl:for-each>
  <xsl:text>&#10;</xsl:text>
  <xsl:for-each select="3000000000, 2147483648, 9223372036854775807, 123456789012345678901234567890, 1e10, 1e30, 2147483647.5, xs:float(3e10)">
    <xsl:text> </xsl:text><xsl:number value="." format="I"/>
  </xsl:for-each>
  <xsl:text>&#10;</xsl:text>
  <xsl:for-each select="3000000000, 2147483648, 9223372036854775807, 123456789012345678901234567890, 1e10, 1e30, 2147483647.5, xs:float(3e10)">
    <xsl:text> </xsl:text><xsl:number value="." format="w"/>
  </xsl:for-each>
  <xsl:text>&#10;</xsl:text>
  <xsl:for-each select="3000000000, 2147483648, 9223372036854775807, 123456789012345678901234567890, 1e10, 1e30, 2147483647.5, xs:float(3e10)">
    <xsl:text> </xsl:text><xsl:number value="." format="Ww" ordinal="yes"/>
  </xsl:for-each>
  <xsl:text>&#10;</xsl:text>
  <xsl:for-each select="3000000000, 2147483648, 9223372036854775807, 123456789012345678901234567890, 1e10, 1e30, 2147483647.5, xs:float(3e10)">
    <xsl:text> </xsl:text><xsl:number value="." format="1" ordinal="yes"/>
  </xsl:for-each>
  <xsl:text>&#10;</xsl:text>
  <xsl:for-each select="3000000000, 2147483648, 9223372036854775807, 123456789012345678901234567890, 1e10, 1e30, 2147483647.5, xs:float(3e10)">
    <xsl:text> </xsl:text><xsl:number value="." format="i" letter-value="alphabetic"/>
  </xsl:for-each>
  <xsl:text>&#10;</xsl:text>
  <xsl:for-each select="3000000000, 2147483648, 9223372036854775807, 123456789012345678901234567890, 1e10, 1e30, 2147483647.5, xs:float(3e10)">
    <xsl:text> </xsl:text><xsl:number value="." format="&#x661;" grouping-separator="," grouping-size="3"/>
  </xsl:for-each>
  <xsl:text>&#10;</xsl:text>
  <xsl:for-each select="3000000000, 2147483648, 9223372036854775807, 123456789012345678901234567890, 1e10, 1e30, 2147483647.5, xs:float(3e10)">
    <xsl:text> </xsl:text><xsl:number value="." format="&#x3b1;"/>
  </xsl:for-each>
  <xsl:text>&#10;</xsl:text>
  <xsl:number value="3000000000, 2, 5000000000" format="1.a.1"/><xsl:text>&#10;</xsl:text>
  <xsl:number value="2" start-at="2147483647"/><xsl:text>&#10;</xsl:text>
  <xsl:number value="99999999999999999999" start-at="5"/><xsl:text>&#10;</xsl:text>
  <xsl:number value="'3000000000'" version="1.0"/><xsl:text>|</xsl:text>
  <xsl:number value="1 div 0e0" version="1.0"/><xsl:text>|</xsl:text>
  <xsl:number value="-3000000000" version="1.0"/>
  <xsl:text>|</xsl:text><xsl:number value="xs:integer('1' || string-join((1 to 310) ! '0'))"/>
</xsl:template>
</xsl:stylesheet>
