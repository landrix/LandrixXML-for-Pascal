<?xml version="1.0" encoding="UTF-8"?>
<!-- err:code keeps the prefix of the xs:QName given to fn:error, also
     from an accumulator with another error in between -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:my="urn:my"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="my err">
  <xsl:mode use-accumulators="a"/>
  <xsl:accumulator name="a" initial-value="0">
    <xsl:accumulator-rule match="*" select="error(xs:QName('my:acc'), 'x')" xmlns:xs="http://www.w3.org/2001/XMLSchema"/>
  </xsl:accumulator>
  <xsl:template match="/">
    <out>
      <xsl:for-each select="1 to 2">
        <xsl:try select="error(QName('urn:my', 'my:bad'), 'x')">
          <xsl:catch select="string($err:code), prefix-from-QName($err:code)"/>
        </xsl:try>
        <xsl:try select="error(QName('urn:other', 'bare'), 'x')">
          <xsl:catch select="string($err:code), count(prefix-from-QName($err:code))"/>
        </xsl:try>
        <xsl:try select="error(QName('http://www.w3.org/2005/xqt-errors', 'e:FOER0001'), 'x')">
          <xsl:catch select="string($err:code)"/>
        </xsl:try>
        <xsl:try select="error()">
          <xsl:catch select="string($err:code)"/>
        </xsl:try>
        <xsl:try select="1 idiv 0">
          <xsl:catch select="string($err:code)"/>
        </xsl:try>
        <xsl:try select="$doc/*/accumulator-before('a')">
          <xsl:catch select="string($err:code)"/>
        </xsl:try>
      </xsl:for-each>
    </out>
  </xsl:template>
  <xsl:variable name="doc" select="/"/>
</xsl:stylesheet>
