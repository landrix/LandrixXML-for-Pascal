<?xml version="1.0" encoding="UTF-8"?>
<!-- current-grouping-key() of a composite key: the parts taken from nodes
     are xs:untypedAtomic and are cast to xs:string (XSLT 3.0 14.2.2), the
     other types stay (Saxon difference grouping-key-string: Saxon keeps
     xs:untypedAtomic; our result in grouping-key-string-composite.ours) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
  <xsl:output omit-xml-declaration="yes"/>
  <xsl:variable name="items" as="element()*"><i n="1">a</i><i n="1">a</i><i n="2">b</i></xsl:variable>
  <xsl:template match="/">
    <out>
      <xsl:for-each-group select="$items" composite="yes" group-by="., xs:integer(@n)">
        <by key="{current-grouping-key()}"
            string="{for $k in current-grouping-key() return $k instance of xs:string}"
            count="{count(current-group())}"/>
      </xsl:for-each-group>
      <xsl:for-each-group select="$items" composite="yes" group-adjacent="@n, 'x'">
        <adjacent key="{current-grouping-key()}"
            string="{for $k in current-grouping-key() return $k instance of xs:string}"
            count="{count(current-group())}"/>
      </xsl:for-each-group>
    </out>
  </xsl:template>
</xsl:stylesheet>
