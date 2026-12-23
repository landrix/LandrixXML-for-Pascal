<?xml version="1.0" encoding="UTF-8"?>
<!-- current-grouping-key() of a key taken from a node: xs:untypedAtomic is
     cast to xs:string (XSLT 3.0 14.2.2), with group-by and with
     group-adjacent; the other types stay, and the groups are the same
     (Saxon difference grouping-key-string: Saxon keeps xs:untypedAtomic;
     our result in grouping-key-string.ours) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
  <xsl:output omit-xml-declaration="yes"/>
  <xsl:variable name="items" as="element()*"><i n="1">a</i><i n="1">a</i><i n="2">b</i></xsl:variable>
  <xsl:template match="/">
    <out>
      <xsl:for-each-group select="$items" group-by="., xs:integer(@n), 'a'">
        <by key="{current-grouping-key()}" string="{current-grouping-key() instance of xs:string}"
            count="{count(current-group())}"/>
      </xsl:for-each-group>
      <xsl:for-each-group select="$items" group-adjacent="@n">
        <adjacent key="{current-grouping-key()}" string="{current-grouping-key() instance of xs:string}"
            count="{count(current-group())}"/>
      </xsl:for-each-group>
    </out>
  </xsl:template>
</xsl:stylesheet>
