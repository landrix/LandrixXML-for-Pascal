<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="#all">
  <xsl:output indent="yes"/>
  <!-- general comparisons with a range, also a long one: the characters of XML -->
  <xsl:function name="f:char" as="xs:boolean">
    <xsl:param name="c" as="xs:integer"/>
    <xsl:sequence select="$c = 9 or $c = (32 to 55295) or (57344 to 65533) = $c or $c = (65536 to 1114111)"/>
  </xsl:function>
  <xsl:function name="f:id" as="item()*"><xsl:param name="v"/><xsl:sequence select="$v"/></xsl:function>
  <xsl:template match="/">
    <xsl:variable name="lo" select="2"/>
    <out>
      <chars><xsl:value-of select="for $i in (8, 9, 31, 32, 55295, 55296, 57343, 57344, 65533, 65534, 65536, 1114111, 1114112) return f:char($i)"/></chars>
      <position><xsl:value-of select="count(doc/n[position() = (2 to 3)]), count(doc/n[position() = $lo to last()]), count(doc/n[xs:integer(position()) = (-9 to 99999999)])"/></position>
      <types><xsl:value-of select="2.0 = (1 to 3), 2.5 = (1 to 3), 2e0 = (1 to 3), xs:byte(3) = (1 to 3), (0, 7) = (1 to 3), (0, 2.0) = (1 to 3), () = (1 to 3)"/></types>
      <attributes><xsl:value-of select="doc/n[position() lt 3][@v = (1 to 5)]/@v, doc/n[position() lt 3][(10 to 20) = @v]/@v"/></attributes>
      <empty><xsl:value-of select="3 = (5 to 1), 3 = (f:id(()) to 4), 3 = (1 to f:id(())), f:id('a') = (5 to 1)"/></empty>
      <not><xsl:value-of select="2 != (2 to 2), 2 != (2 to 3), 2 &lt; (1 to 3)"/></not>
      <error><xsl:for-each select="1 to 3">
        <xsl:try>
          <xsl:value-of select="if (. = 1) then f:id('a') = (1 to 3) else if (. = 2) then . = (1 to f:id('z')) else . = (f:id(1.5) to 3)"/>
          <xsl:catch xmlns:err="http://www.w3.org/2005/xqt-errors"><xsl:value-of select="local-name-from-QName($err:code)"/>,</xsl:catch>
        </xsl:try></xsl:for-each>
      </error>
    </out>
  </xsl:template>
</xsl:stylesheet>
